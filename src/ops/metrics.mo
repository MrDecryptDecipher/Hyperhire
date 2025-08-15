// src/ops/metrics.mo
// Production-level metrics utilities for Airbnb-style backend
// Provides Prometheus-compatible metrics formatting and calculation utilities

import Time "mo:base/Time";
import Nat "mo:base/Nat";
import Int "mo:base/Int";
import Text "mo:base/Text";
import Array "mo:base/Array";
import Float "mo:base/Float";

module {
  // Metric data types
  public type MetricData = {
    reservations_created: Nat;
    reservations_confirmed: Nat;
    reservations_cancelled: Nat;
    holds_expired: Nat;
    api_requests_total: Nat;
    api_errors_total: Nat;
    search_requests: Nat;
    availability_checks: Nat;
    auth_attempts: Nat;
    auth_failures: Nat;
    avg_response_time_ms: Nat;
    max_response_time_ms: Nat;
    min_response_time_ms: Nat;
    system_start_time: Int;
    last_heartbeat: Int;
  };

  public type MetricsSummary = {
    reservations: { created: Nat; confirmed: Nat; cancelled: Nat };
    api: { requests: Nat; errors: Nat; error_rate: Float };
    performance: { avg_ms: Nat; max_ms: Nat; min_ms: Nat };
    systemInfo: { uptime_seconds: Nat; last_heartbeat: Int };
  };

  // Create empty metrics data
  public func createEmptyMetrics() : MetricData {
    {
      reservations_created = 0;
      reservations_confirmed = 0;
      reservations_cancelled = 0;
      holds_expired = 0;
      api_requests_total = 0;
      api_errors_total = 0;
      search_requests = 0;
      availability_checks = 0;
      auth_attempts = 0;
      auth_failures = 0;
      avg_response_time_ms = 0;
      max_response_time_ms = 0;
      min_response_time_ms = 999999;
      system_start_time = Time.now();
      last_heartbeat = Time.now();
    }
  };

  // Utility functions for updating metrics
  public func incrementReservationsCreated(metrics: MetricData) : MetricData {
    {
      reservations_created = metrics.reservations_created + 1;
      reservations_confirmed = metrics.reservations_confirmed;
      reservations_cancelled = metrics.reservations_cancelled;
      holds_expired = metrics.holds_expired;
      api_requests_total = metrics.api_requests_total;
      api_errors_total = metrics.api_errors_total;
      search_requests = metrics.search_requests;
      availability_checks = metrics.availability_checks;
      auth_attempts = metrics.auth_attempts;
      auth_failures = metrics.auth_failures;
      avg_response_time_ms = metrics.avg_response_time_ms;
      max_response_time_ms = metrics.max_response_time_ms;
      min_response_time_ms = metrics.min_response_time_ms;
      system_start_time = metrics.system_start_time;
      last_heartbeat = metrics.last_heartbeat;
    }
  };

  public func incrementApiRequests(metrics: MetricData) : MetricData {
    {
      reservations_created = metrics.reservations_created;
      reservations_confirmed = metrics.reservations_confirmed;
      reservations_cancelled = metrics.reservations_cancelled;
      holds_expired = metrics.holds_expired;
      api_requests_total = metrics.api_requests_total + 1;
      api_errors_total = metrics.api_errors_total;
      search_requests = metrics.search_requests;
      availability_checks = metrics.availability_checks;
      auth_attempts = metrics.auth_attempts;
      auth_failures = metrics.auth_failures;
      avg_response_time_ms = metrics.avg_response_time_ms;
      max_response_time_ms = metrics.max_response_time_ms;
      min_response_time_ms = metrics.min_response_time_ms;
      system_start_time = metrics.system_start_time;
      last_heartbeat = metrics.last_heartbeat;
    }
  };

  public func incrementApiErrors(metrics: MetricData) : MetricData {
    {
      reservations_created = metrics.reservations_created;
      reservations_confirmed = metrics.reservations_confirmed;
      reservations_cancelled = metrics.reservations_cancelled;
      holds_expired = metrics.holds_expired;
      api_requests_total = metrics.api_requests_total;
      api_errors_total = metrics.api_errors_total + 1;
      search_requests = metrics.search_requests;
      availability_checks = metrics.availability_checks;
      auth_attempts = metrics.auth_attempts;
      auth_failures = metrics.auth_failures;
      avg_response_time_ms = metrics.avg_response_time_ms;
      max_response_time_ms = metrics.max_response_time_ms;
      min_response_time_ms = metrics.min_response_time_ms;
      system_start_time = metrics.system_start_time;
      last_heartbeat = metrics.last_heartbeat;
    }
  };

  // Calculate uptime from metrics data
  public func calculateUptimeSeconds(metrics: MetricData) : Nat {
    let now = Time.now();
    let uptimeNs = now - metrics.system_start_time;
    Int.abs(uptimeNs) / 1_000_000_000
  };

  // Generate metrics summary from data
  public func generateMetricsSummary(metrics: MetricData) : MetricsSummary {
    let error_rate = if (metrics.api_requests_total > 0) {
      Float.fromInt(metrics.api_errors_total) / Float.fromInt(metrics.api_requests_total)
    } else { 0.0 };

    {
      reservations = {
        created = metrics.reservations_created;
        confirmed = metrics.reservations_confirmed;
        cancelled = metrics.reservations_cancelled;
      };
      api = {
        requests = metrics.api_requests_total;
        errors = metrics.api_errors_total;
        error_rate = error_rate;
      };
      performance = {
        avg_ms = metrics.avg_response_time_ms;
        max_ms = metrics.max_response_time_ms;
        min_ms = if (metrics.min_response_time_ms == 999999) 0 else metrics.min_response_time_ms;
      };
      systemInfo = {
        uptime_seconds = calculateUptimeSeconds(metrics);
        last_heartbeat = metrics.last_heartbeat;
      };
    }
  };

  // Render Prometheus format metrics from data
  public func renderPrometheusMetrics(metrics: MetricData) : Text {
    let uptime = calculateUptimeSeconds(metrics);
    let error_rate = if (metrics.api_requests_total > 0) {
      Float.fromInt(metrics.api_errors_total) / Float.fromInt(metrics.api_requests_total)
    } else { 0.0 };

    "# HELP hyperhire_reservations_created_total Total number of reservations created\n" #
    "# TYPE hyperhire_reservations_created_total counter\n" #
    "hyperhire_reservations_created_total " # Nat.toText(metrics.reservations_created) # "\n\n" #

    "# HELP hyperhire_reservations_confirmed_total Total number of reservations confirmed\n" #
    "# TYPE hyperhire_reservations_confirmed_total counter\n" #
    "hyperhire_reservations_confirmed_total " # Nat.toText(metrics.reservations_confirmed) # "\n\n" #

    "# HELP hyperhire_reservations_cancelled_total Total number of reservations cancelled\n" #
    "# TYPE hyperhire_reservations_cancelled_total counter\n" #
    "hyperhire_reservations_cancelled_total " # Nat.toText(metrics.reservations_cancelled) # "\n\n" #

    "# HELP hyperhire_holds_expired_total Total number of expired holds\n" #
    "# TYPE hyperhire_holds_expired_total counter\n" #
    "hyperhire_holds_expired_total " # Nat.toText(metrics.holds_expired) # "\n\n" #

    "# HELP hyperhire_api_requests_total Total number of API requests\n" #
    "# TYPE hyperhire_api_requests_total counter\n" #
    "hyperhire_api_requests_total " # Nat.toText(metrics.api_requests_total) # "\n\n" #

    "# HELP hyperhire_api_errors_total Total number of API errors\n" #
    "# TYPE hyperhire_api_errors_total counter\n" #
    "hyperhire_api_errors_total " # Nat.toText(metrics.api_errors_total) # "\n\n" #

    "# HELP hyperhire_search_requests_total Total number of search requests\n" #
    "# TYPE hyperhire_search_requests_total counter\n" #
    "hyperhire_search_requests_total " # Nat.toText(metrics.search_requests) # "\n\n" #

    "# HELP hyperhire_availability_checks_total Total number of availability checks\n" #
    "# TYPE hyperhire_availability_checks_total counter\n" #
    "hyperhire_availability_checks_total " # Nat.toText(metrics.availability_checks) # "\n\n" #

    "# HELP hyperhire_auth_attempts_total Total number of authentication attempts\n" #
    "# TYPE hyperhire_auth_attempts_total counter\n" #
    "hyperhire_auth_attempts_total " # Nat.toText(metrics.auth_attempts) # "\n\n" #

    "# HELP hyperhire_auth_failures_total Total number of authentication failures\n" #
    "# TYPE hyperhire_auth_failures_total counter\n" #
    "hyperhire_auth_failures_total " # Nat.toText(metrics.auth_failures) # "\n\n" #

    "# HELP hyperhire_response_time_avg_ms Average response time in milliseconds\n" #
    "# TYPE hyperhire_response_time_avg_ms gauge\n" #
    "hyperhire_response_time_avg_ms " # Nat.toText(metrics.avg_response_time_ms) # "\n\n" #

    "# HELP hyperhire_response_time_max_ms Maximum response time in milliseconds\n" #
    "# TYPE hyperhire_response_time_max_ms gauge\n" #
    "hyperhire_response_time_max_ms " # Nat.toText(metrics.max_response_time_ms) # "\n\n" #

    "# HELP hyperhire_uptime_seconds System uptime in seconds\n" #
    "# TYPE hyperhire_uptime_seconds gauge\n" #
    "hyperhire_uptime_seconds " # Nat.toText(uptime) # "\n\n" #

    "# HELP hyperhire_api_error_rate API error rate (0.0 to 1.0)\n" #
    "# TYPE hyperhire_api_error_rate gauge\n" #
    "hyperhire_api_error_rate " # Float.toText(error_rate) # "\n"
  };

  // Create fresh metrics data (for testing/reset)
  public func createFreshMetrics() : MetricData {
    createEmptyMetrics()
  };

  // Update response time in metrics
  public func updateResponseTime(metrics: MetricData, responseTimeMs: Nat) : MetricData {
    let newMax = if (responseTimeMs > metrics.max_response_time_ms) responseTimeMs else metrics.max_response_time_ms;
    let newMin = if (responseTimeMs < metrics.min_response_time_ms) responseTimeMs else metrics.min_response_time_ms;
    let newAvg = (metrics.avg_response_time_ms + responseTimeMs) / 2;

    {
      reservations_created = metrics.reservations_created;
      reservations_confirmed = metrics.reservations_confirmed;
      reservations_cancelled = metrics.reservations_cancelled;
      holds_expired = metrics.holds_expired;
      api_requests_total = metrics.api_requests_total;
      api_errors_total = metrics.api_errors_total;
      search_requests = metrics.search_requests;
      availability_checks = metrics.availability_checks;
      auth_attempts = metrics.auth_attempts;
      auth_failures = metrics.auth_failures;
      avg_response_time_ms = newAvg;
      max_response_time_ms = newMax;
      min_response_time_ms = newMin;
      system_start_time = metrics.system_start_time;
      last_heartbeat = metrics.last_heartbeat;
    }
  };

  // Update heartbeat in metrics
  public func updateHeartbeat(metrics: MetricData) : MetricData {
    {
      reservations_created = metrics.reservations_created;
      reservations_confirmed = metrics.reservations_confirmed;
      reservations_cancelled = metrics.reservations_cancelled;
      holds_expired = metrics.holds_expired;
      api_requests_total = metrics.api_requests_total;
      api_errors_total = metrics.api_errors_total;
      search_requests = metrics.search_requests;
      availability_checks = metrics.availability_checks;
      auth_attempts = metrics.auth_attempts;
      auth_failures = metrics.auth_failures;
      avg_response_time_ms = metrics.avg_response_time_ms;
      max_response_time_ms = metrics.max_response_time_ms;
      min_response_time_ms = metrics.min_response_time_ms;
      system_start_time = metrics.system_start_time;
      last_heartbeat = Time.now();
    }
  };
}
