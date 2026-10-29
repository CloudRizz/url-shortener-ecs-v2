package main

import (
    "net/http"
    "net/http/httptest"
    "testing"
)

// Verify requests without an API key are rejected
func TestRequireAPIKeyRejectsMissingKey(t *testing.T) {

    // Configure a test-only API key
    t.Setenv("DASHBOARD_API_KEY", "test-secret")

    // Create a protected HTTP handler
    handler := requireAPIKey(func(w http.ResponseWriter, r *http.Request) {
        w.WriteHeader(http.StatusOK)
    })

    // Simulate a request without an Authorization header
    request := httptest.NewRequest(http.MethodGet, "/summary", nil)
    response := httptest.NewRecorder()

    // Execute the request against our protected handler
    handler(response, request)

    // Verify the API rejects the unauthenticated request
    if response.Code != http.StatusUnauthorized {
        t.Fatalf("Expected HTTP 401, got %d", response.Code)
    }
}

// Verify requests with an incorrect API key are rejected
func TestRequireAPIKeyRejectsInvalidKey(t *testing.T) {

    // Configure the expected dashboard API key
    t.Setenv("DASHBOARD_API_KEY", "correct-secret")

    // Create a protected handler
    handler := requireAPIKey(func(w http.ResponseWriter, r *http.Request) {
        w.WriteHeader(http.StatusOK)
    })

    // Simulate a request using an incorrect bearer token
    request := httptest.NewRequest(http.MethodGet, "/summary", nil)
    request.Header.Set("Authorization", "Bearer wrong-secret")
    response := httptest.NewRecorder()

    // Execute the request against the authentication middleware
    handler(response, request)

    // Verify access is denied
    if response.Code != http.StatusUnauthorized {
        t.Fatalf("Expected HTTP 401, got %d", response.Code)
    }
}

// Verify a valid API key allows access to the dashboard
func TestRequireAPIKeyAcceptsValidKey(t *testing.T) {

    // Configure the expected API key
    t.Setenv("DASHBOARD_API_KEY", "correct-secret")

    // Create a protected HTTP handler
    handler := requireAPIKey(func(w http.ResponseWriter, r *http.Request) {
        w.WriteHeader(http.StatusOK)
    })

    // Send a request with the correct bearer token
    request := httptest.NewRequest(http.MethodGet, "/summary", nil)
    request.Header.Set("Authorization", "Bearer correct-secret")
    response := httptest.NewRecorder()

    // Execute the request
    handler(response, request)

    // Verify authentication succeeds
    if response.Code != http.StatusOK {
        t.Fatalf("Expected HTTP 200, got %d", response.Code)
    }
}