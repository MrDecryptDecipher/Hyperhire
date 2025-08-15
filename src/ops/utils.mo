// src/ops/utils.mo
// Operational utilities and helpers for Airbnb-style backend
// Provides common operational functions and system utilities

import Time "mo:base/Time";
import Nat "mo:base/Nat";
import Int "mo:base/Int";
import Text "mo:base/Text";
import Array "mo:base/Array";
import Float "mo:base/Float";
import Buffer "mo:base/Buffer";
import Result "mo:base/Result";
import Random "mo:base/Random";

import Metrics "./metrics";
import Monitoring "./monitoring";
import Deployment "./deployment";
import Logging "./logging";

module {
  // Request tracking
  public type RequestInfo = {
    id: Text;
    method: Text;
    path: Text;
    startTime: Int;
    endTime: ?Int;
    statusCode: ?Nat;
    userId: ?Text;
  };

  // Performance tracking
  public type PerformanceMetrics = {
    requestId: Text;
    duration: Nat; // milliseconds
    memoryUsed: Nat;
    cpuTime: Nat;
  };

  // Get default metrics data for module
  private func getDefaultMetrics() : Metrics.MetricData {
    Metrics.createEmptyMetrics()
  };

  // Generate unique request ID (simplified for module)
  public func generateRequestId() : Text {
    "REQ-" # Int.toText(Time.now() / 1_000_000) # "-" # Nat.toText(0)
  };

  // Start request tracking (simplified for module)
  public func startRequest(method: Text, path: Text, userId: ?Text) : Text {
    let requestId = generateRequestId();

    // Log request start
    Logging.logRequest(#Info, "Request started: " # method # " " # path, requestId, userId, null);

    requestId
  };

  // End request tracking (simplified for module)
  public func endRequest(requestId: Text, statusCode: Nat) {
    let statusText = Nat.toText(statusCode);

    // Log request completion
    Logging.logRequest(
      #Info,
      "Request completed (" # statusText # ")",
      requestId,
      null,
      ?("{\"statusCode\":" # statusText # "}")
    );

    // Track errors
    if (statusCode >= 500) {
      Logging.logRequest(#Error, "Server error: " # statusText, requestId, null, null);
    };
  };

  // Get active requests (empty for module)
  public func getActiveRequests() : [RequestInfo] {
    []
  };

  // Get request count (zero for module)
  public func getRequestCount() : Nat {
    0
  };

  // System initialization (simplified for module)
  public func initializeSystem() {
    // Initialize deployment configuration
    let deployment = Deployment.initializeDeployment(
      #Production,
      "1.0.0",
      "system",
      ?"main-branch"
    );

    // Initialize feature flags
    Deployment.initializeFeatureFlags();

    // Configure logging
    Logging.configureLogging({
      minLevel = #Info;
      maxEntries = 1000;
      enableConsole = true;
      enableStructured = true;
    });

    // Log system startup
    Logging.logInfo("System initialized successfully", "SYSTEM");
    Logging.logInfo("Deployment: " # Deployment.getConfigurationSummary(), "SYSTEM");
  };

  // Perform system health check (simplified for module)
  public func performSystemHealthCheck() : Monitoring.SystemHealth {
    let metrics = Metrics.generateMetricsSummary(getDefaultMetrics());

    Monitoring.performHealthCheck(
      metrics.api.requests,
      metrics.api.errors,
      metrics.performance.avg_ms,
      metrics.performance.max_ms,
      metrics.systemInfo.uptime_seconds
    )
  };

  // Generate operational dashboard data (simplified for module)
  public func getOperationalDashboard() : Text {
    let metrics = Metrics.generateMetricsSummary(getDefaultMetrics());
    let health = performSystemHealthCheck();
    let deployment = Deployment.deploymentInfoToJSON();
    let logStats = Logging.getLogStatistics();

    "{\"metrics\":{" #
    "\"reservations\":{\"created\":" # Nat.toText(metrics.reservations.created) #
    ",\"confirmed\":" # Nat.toText(metrics.reservations.confirmed) #
    ",\"cancelled\":" # Nat.toText(metrics.reservations.cancelled) # "}," #
    "\"api\":{\"requests\":" # Nat.toText(metrics.api.requests) #
    ",\"errors\":" # Nat.toText(metrics.api.errors) #
    ",\"errorRate\":" # Float.toText(metrics.api.error_rate) # "}," #
    "\"performance\":{\"avgMs\":" # Nat.toText(metrics.performance.avg_ms) #
    ",\"maxMs\":" # Nat.toText(metrics.performance.max_ms) # "}," #
    "\"system\":{\"uptime\":" # Nat.toText(metrics.systemInfo.uptime_seconds) #
    ",\"activeRequests\":0}" #
    "},\"health\":" # Monitoring.healthCheckToJSON(health) #
    ",\"deployment\":" # deployment #
    ",\"logging\":{\"total\":" # Nat.toText(logStats.totalLogs) #
    ",\"errors\":" # Nat.toText(logStats.errorLogs) #
    ",\"warnings\":" # Nat.toText(logStats.warningLogs) # "}}"
  };

  // Emergency system reset (simplified for module)
  public func emergencyReset() {
    Logging.logWarning("Emergency system reset initiated", "SYSTEM");

    // Clear logs
    Logging.clearLogs();

    // Reset deployment status
    Deployment.setDeploymentStatus(#Deployed);

    Logging.logInfo("Emergency system reset completed", "SYSTEM");
  };

  // Validate system integrity
  public func validateSystemIntegrity() : Result.Result<Text, Text> {
    // Check deployment readiness
    switch (Deployment.validateDeploymentReadiness()) {
      case (#err(msg)) return #err("Deployment validation failed: " # msg);
      case (#ok(_)) { /* continue */ };
    };
    
    // Check system health
    let health = performSystemHealthCheck();
    switch (health.overall) {
      case (#Unhealthy) return #err("System health check failed");
      case (#Degraded) return #err("System is in degraded state");
      case (#Healthy) { /* continue */ };
    };
    
    // Check for critical errors in logs
    let errorLogs = Logging.getLogEntriesByLevel(#Critical);
    if (errorLogs.size() > 0) {
      return #err("Critical errors found in logs");
    };
    
    #ok("System integrity validated successfully")
  };

  // Get system status summary (simplified for module)
  public func getSystemStatus() : Text {
    let health = performSystemHealthCheck();
    let deployment = Deployment.getConfigurationSummary();
    let uptime = Metrics.generateMetricsSummary(getDefaultMetrics()).systemInfo.uptime_seconds;

    "Status: " # Monitoring.healthStatusToText(health.overall) #
    " | " # deployment #
    " | Active Requests: 0" #
    " | Uptime: " # Nat.toText(uptime) # "s"
  };

  // Cleanup old data (simplified for module)
  public func performMaintenance() {
    Logging.logInfo("Starting system maintenance", "MAINTENANCE");

    // Clear old alerts
    Monitoring.clearAlerts();

    Logging.logInfo("System maintenance completed", "MAINTENANCE");
  };

  // Export system data for backup (simplified for module)
  public func exportSystemData() : Text {
    let metrics = Metrics.renderPrometheusMetrics(getDefaultMetrics());
    let logs = Logging.logsToJSON(Logging.getRecentLogEntries(100));
    let deployment = Deployment.deploymentInfoToJSON();
    let features = Deployment.featureFlagsToJSON();

    "{\"timestamp\":" # Int.toText(Time.now()) #
    ",\"metrics\":\"" # Text.replace(metrics, #char '\n', "\\n") #
    "\",\"logs\":" # logs #
    ",\"deployment\":" # deployment #
    ",\"features\":" # features # "}"
  };
}
