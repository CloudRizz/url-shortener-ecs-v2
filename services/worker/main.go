package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	_ "github.com/lib/pq"

	// Load AWS credentials, region and SDK configuration
	"github.com/aws/aws-sdk-go-v2/config"

	// Create an Amazon SQS client
	"github.com/aws/aws-sdk-go-v2/service/sqs"
)

var db *sql.DB

// Reuse one SQS client for the lifetime of the worker
var sqsClient *sqs.Client

type ClickEvent struct {
	ShortCode string `json:"short_code"`
	IP        string `json:"ip"`
	UserAgent string `json:"user_agent"`
	Referer   string `json:"referer"`
	Timestamp string `json:"timestamp"`
}

// Store the message ID, payload and acknowledgement handle
type SQSMessage struct {
    MessageID     string
    Body          string
    ReceiptHandle string
}

func main() {
	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		log.Fatal("DATABASE_URL is required")
	}

	var err error
	db, err = sql.Open("postgres", dbURL)
	if err != nil {
		log.Fatalf("Failed to connect to database: %v", err)
	}
	defer db.Close()

	db.SetMaxOpenConns(10)
	db.SetMaxIdleConns(3)
	db.SetConnMaxLifetime(5 * time.Minute)
	waitForDB()
	migrate()

	sqsQueue := os.Getenv("SQS_QUEUE_URL")
	if sqsQueue == "" {
		log.Fatal("SQS_QUEUE_URL is required")
	}

	// Load AWS configuration from environment variables or the ECS task role
	awsConfig, err := config.LoadDefaultConfig(context.Background())
	if err != nil {
		log.Fatalf("Failed to load AWS configuration: %v", err)
	}

	// Use LocalStack locally and the default AWS endpoint in production
	sqsClient = sqs.NewFromConfig(awsConfig, func(options *sqs.Options) {
		if endpoint := os.Getenv("AWS_ENDPOINT_URL"); endpoint != "" {
			options.BaseEndpoint = &endpoint
		}
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	// Health check endpoint
	go func() {
		mux := http.NewServeMux()
		mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
			status := "ok"
			if err := db.Ping(); err != nil {
				status = "unhealthy"
				w.WriteHeader(http.StatusServiceUnavailable)
			}
			w.Header().Set("Content-Type", "application/json")
			json.NewEncoder(w).Encode(map[string]string{"status": status, "service": "worker"})
		})
		port := getEnv("HEALTH_PORT", "8090")
		log.Printf("Worker health check on :%s", port)
		http.ListenAndServe(":"+port, mux)
	}()

	// Graceful shutdown
	sigChan := make(chan os.Signal, 1)
	signal.Notify(sigChan, syscall.SIGINT, syscall.SIGTERM)
	go func() {
		<-sigChan
		log.Println("Shutting down worker...")
		cancel()
	}()

	log.Println("Analytics worker started, polling SQS...")
	pollSQS(ctx, sqsQueue)
}

func migrate() {
	migrations := []string{
		`CREATE TABLE IF NOT EXISTS click_events (
			id SERIAL PRIMARY KEY,
			short_code VARCHAR(16) NOT NULL,
			ip_address VARCHAR(45),
			user_agent TEXT,
			referer TEXT,
			clicked_at TIMESTAMP NOT NULL,
			processed_at TIMESTAMP DEFAULT NOW()
		)`,
		// Add an SQS message ID without deleting existing click data
		`ALTER TABLE click_events ADD COLUMN IF NOT EXISTS message_id TEXT`,

		// Prevent the same SQS message from being recorded twice
		`CREATE UNIQUE INDEX IF NOT EXISTS idx_click_events_message_id
		ON click_events(message_id)`,
		`CREATE INDEX IF NOT EXISTS idx_click_events_short_code ON click_events(short_code)`,
		`CREATE INDEX IF NOT EXISTS idx_click_events_clicked_at ON click_events(clicked_at)`,
		`CREATE TABLE IF NOT EXISTS click_stats_hourly (
			short_code VARCHAR(16) NOT NULL,
			hour TIMESTAMP NOT NULL,
			clicks INTEGER DEFAULT 0,
			unique_ips INTEGER DEFAULT 0,
			PRIMARY KEY (short_code, hour)
		)`,
	}
	for _, m := range migrations {
		if _, err := db.Exec(m); err != nil {
			log.Fatalf("Migration failed: %v", err)
		}
	}
	log.Println("Worker migrations complete")
}

func pollSQS(ctx context.Context, queueURL string) {
	for {
		select {
		case <-ctx.Done():
			log.Println("Worker stopped")
			return
		default:
			// Pass the context so long polling stops during shutdown
			messages := receiveSQSMessages(ctx, queueURL)
		for _, msg := range messages {
			// Process the message body before acknowledging it
			if err := processClickEvent(msg.MessageID, msg.Body); err != nil {
				log.Printf("Failed to process event: %v", err)
				continue
			}

			// Delete the message only after successful database processing
			if err := deleteSQSMessage(ctx, queueURL, msg.ReceiptHandle); err != nil {
				log.Printf("Failed to delete SQS message: %v", err)
				continue
			}

			// Acknowledgement will be implemented in the next step
			log.Printf("Processed click event: %s", msg.Body)
		}
			if len(messages) == 0 {
				time.Sleep(5 * time.Second)
			}
		}
	}
}

// Receive up to 10 SQS messages using long polling
func receiveSQSMessages(ctx context.Context, queueURL string) []SQSMessage {
    result, err := sqsClient.ReceiveMessage(ctx, &sqs.ReceiveMessageInput{
        QueueUrl:            &queueURL,
        MaxNumberOfMessages: 10,
        WaitTimeSeconds:     20,
    })
    if err != nil {
        // Log errors without terminating the worker
        log.Printf("Failed to receive SQS messages: %v", err)
        return nil
    }

	// Preserve message details for processing and SQS acknowledgement
	messages := make([]SQSMessage, 0, len(result.Messages))

	for _, message := range result.Messages {

		// Skip messages missing required fields
		if message.MessageId == nil ||
			message.Body == nil ||
			message.ReceiptHandle == nil {
			log.Println("Skipping incomplete SQS message")
			continue
		}

		messages = append(messages, SQSMessage{
			MessageID:     *message.MessageId,
			Body:          *message.Body,
			ReceiptHandle: *message.ReceiptHandle,
		})
	}

    return messages
}

// Delete an SQS message only after successful processing
func deleteSQSMessage(ctx context.Context, queueURL, receiptHandle string) error {
    _, err := sqsClient.DeleteMessage(ctx, &sqs.DeleteMessageInput{
        QueueUrl:      &queueURL,
        ReceiptHandle: &receiptHandle,
    })

    return err
}

func processClickEvent(messageID, raw string) error {
    var event ClickEvent
    if err := json.Unmarshal([]byte(raw), &event); err != nil {
        return err
    }

    clickedAt, err := time.Parse(time.RFC3339, event.Timestamp)
    if err != nil {
        clickedAt = time.Now().UTC()
    }

    // Begin a transaction so both database updates succeed or fail together
    tx, err := db.BeginTx(context.Background(), nil)
    if err != nil {
        return err
    }
    defer tx.Rollback()

    // Insert only if this SQS message has not already been processed
    result, err := tx.Exec(
        `INSERT INTO click_events
            (message_id, short_code, ip_address, user_agent, referer, clicked_at)
         VALUES ($1, $2, $3, $4, $5, $6)
         ON CONFLICT (message_id) DO NOTHING`,
        messageID, event.ShortCode, event.IP,
        event.UserAgent, event.Referer, clickedAt,
    )
    if err != nil {
        return err
    }

    rows, err := result.RowsAffected()
    if err != nil {
        return err
    }

    // Already processed: commit without incrementing analytics again
    if rows == 0 {
        log.Printf("Duplicate SQS message skipped: %s", messageID)
        return tx.Commit()
    }

    // Update hourly analytics in the same transaction
    hour := clickedAt.Truncate(time.Hour)
    _, err = tx.Exec(
        `INSERT INTO click_stats_hourly (short_code, hour, clicks, unique_ips)
         VALUES ($1, $2, 1, 1)
         ON CONFLICT (short_code, hour)
         DO UPDATE SET clicks = click_stats_hourly.clicks + 1`,
        event.ShortCode, hour,
    )
    if err != nil {
        return err
    }

    // Persist both updates together
    return tx.Commit()
}

func getEnv(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func waitForDB() {
	for i := 0; i < 30; i++ {
		if err := db.Ping(); err == nil {
			return
		}
		log.Printf("Waiting for database... (%d/30)", i+1)
		time.Sleep(time.Second)
	}
	log.Fatal("Database not ready after 30s")
}
