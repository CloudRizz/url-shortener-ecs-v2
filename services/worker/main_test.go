package main

import (
	"database/sql"
	"fmt"
	"os"
	"testing"
	"time"

	_ "github.com/lib/pq"
)

func TestProcessClickEventIdempotency(t *testing.T) {
	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		t.Skip("DATABASE_URL is required for integration testing")
	}

	var err error
	db, err = sql.Open("postgres", dbURL)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()

	if err := db.Ping(); err != nil {
		t.Fatal(err)
	}

	// Use a unique identifier so repeated test runs do not conflict
	messageID := fmt.Sprintf("integration-test-%d", time.Now().UnixNano())
	shortCode := "test1234"
	hour := time.Now().UTC().Truncate(time.Hour)

	raw := fmt.Sprintf(
		`{"short_code":"%s","ip":"127.0.0.1","user_agent":"go-test","referer":"","timestamp":"%s"}`,
		shortCode,
		hour.Format(time.RFC3339),
	)

	// Capture the hourly count before processing
	var before int
	err = db.QueryRow(
		`SELECT COALESCE(
			(SELECT clicks FROM click_stats_hourly
			 WHERE short_code = $1 AND hour = $2), 0)`,
		shortCode, hour,
	).Scan(&before)
	if err != nil {
		t.Fatal(err)
	}

	// Simulate SQS delivering the same message twice
	for i := 0; i < 2; i++ {
		if err := processClickEvent(messageID, raw); err != nil {
			t.Fatalf("Processing attempt %d failed: %v", i+1, err)
		}
	}

	// Verify only one raw event was inserted
	var eventCount int
	err = db.QueryRow(
		`SELECT COUNT(*) FROM click_events WHERE message_id = $1`,
		messageID,
	).Scan(&eventCount)
	if err != nil {
		t.Fatal(err)
	}
	if eventCount != 1 {
		t.Fatalf("Expected 1 click event, got %d", eventCount)
	}

	// Verify hourly clicks increased only once
	var after int
	err = db.QueryRow(
		`SELECT clicks FROM click_stats_hourly
		 WHERE short_code = $1 AND hour = $2`,
		shortCode, hour,
	).Scan(&after)
	if err != nil {
		t.Fatal(err)
	}
	if after != before+1 {
		t.Fatalf("Expected hourly clicks to increase by 1, got %d", after-before)
	}

	t.Log("Idempotency verified: 2 processing attempts, 1 recorded click")
}
