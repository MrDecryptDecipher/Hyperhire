// src/ops/logging.mo
// Production-level logging infrastructure for Airbnb-style backend
// Provides structured logging, log levels, and log management

import Time "mo:base/Time";
import Nat "mo:base/Nat";
import Int "mo:base/Int";
import Text "mo:base/Text";
import Array "mo:base/Array";
import Buffer "mo:base/Buffer";
import Debug "mo:base/Debug";

module {
  // Log levels
  public type LogLevel = {
    #Debug;
    #Info;
    #Warning;
    #Error;
    #Critical;
  };

  // Log entry structure
  public type LogEntry = {
    level: LogLevel;
    message: Text;
    timestamp: Int;
    component: Text;
    userId: ?Text;
    requestId: ?Text;
    metadata: ?Text; // JSON string for additional data
  };

  // Log configuration
  public type LogConfig = {
    minLevel: LogLevel;
    maxEntries: Nat;
    enableConsole: Bool;
    enableStructured: Bool;
  };

  // Default configuration (static for module)
  private let default_config : LogConfig = {
    minLevel = #Info;
    maxEntries = 1000;
    enableConsole = true;
    enableStructured = true;
  };

  // Log level priorities for filtering
  private func logLevelPriority(level: LogLevel) : Nat {
    switch (level) {
      case (#Debug) 0;
      case (#Info) 1;
      case (#Warning) 2;
      case (#Error) 3;
      case (#Critical) 4;
    }
  };

  // Check if log level should be recorded
  private func shouldLog(level: LogLevel) : Bool {
    logLevelPriority(level) >= logLevelPriority(default_config.minLevel)
  };

  // Core logging function (simplified for module)
  private func log(
    level: LogLevel,
    message: Text,
    component: Text,
    userId: ?Text,
    requestId: ?Text,
    metadata: ?Text
  ) {
    if (not shouldLog(level)) return;

    // Console logging only for module version
    let levelText = logLevelToText(level);
    let timestamp = Int.toText(Time.now());
    Debug.print("[" # levelText # "] " # timestamp # " " # component # ": " # message);
  };

  // Public logging functions
  public func logDebug(message: Text, component: Text, userId: ?Text, requestId: ?Text, metadata: ?Text) {
    log(#Debug, message, component, userId, requestId, metadata);
  };

  public func info(message: Text, component: Text, userId: ?Text, requestId: ?Text, metadata: ?Text) {
    log(#Info, message, component, userId, requestId, metadata);
  };

  public func warning(message: Text, component: Text, userId: ?Text, requestId: ?Text, metadata: ?Text) {
    log(#Warning, message, component, userId, requestId, metadata);
  };

  public func error(message: Text, component: Text, userId: ?Text, requestId: ?Text, metadata: ?Text) {
    log(#Error, message, component, userId, requestId, metadata);
  };

  public func critical(message: Text, component: Text, userId: ?Text, requestId: ?Text, metadata: ?Text) {
    log(#Critical, message, component, userId, requestId, metadata);
  };

  // Simplified logging functions
  public func logInfo(message: Text, component: Text) {
    info(message, component, null, null, null);
  };

  public func logError(message: Text, component: Text) {
    error(message, component, null, null, null);
  };

  public func logWarning(message: Text, component: Text) {
    warning(message, component, null, null, null);
  };

  // Request-specific logging
  public func logRequest(
    level: LogLevel,
    message: Text,
    requestId: Text,
    userId: ?Text,
    metadata: ?Text
  ) {
    log(level, message, "API", userId, ?requestId, metadata);
  };

  // Authentication logging
  public func logAuth(
    level: LogLevel,
    message: Text,
    userId: Text,
    metadata: ?Text
  ) {
    log(level, message, "AUTH", ?userId, null, metadata);
  };

  // Reservation logging
  public func logReservation(
    level: LogLevel,
    message: Text,
    reservationId: Text,
    userId: ?Text
  ) {
    let metadata = "{\"reservationId\":\"" # reservationId # "\"}";
    log(level, message, "RESERVATION", userId, null, ?metadata);
  };

  // Get log entries (empty for module version)
  public func getLogEntries() : [LogEntry] {
    []
  };

  // Get log entries by level (empty for module version)
  public func getLogEntriesByLevel(level: LogLevel) : [LogEntry] {
    []
  };

  // Get log entries by component (empty for module version)
  public func getLogEntriesByComponent(component: Text) : [LogEntry] {
    []
  };

  // Get recent log entries (empty for module version)
  public func getRecentLogEntries(count: Nat) : [LogEntry] {
    []
  };

  // Get log statistics (mock for module version)
  public func getLogStatistics() : {
    totalLogs: Nat;
    debugLogs: Nat;
    infoLogs: Nat;
    warningLogs: Nat;
    errorLogs: Nat;
    criticalLogs: Nat;
  } {
    {
      totalLogs = 0;
      debugLogs = 0;
      infoLogs = 0;
      warningLogs = 0;
      errorLogs = 0;
      criticalLogs = 0;
    }
  };

  // Configure logging (no-op for module)
  public func configureLogging(config: LogConfig) {
    // No-op for module version
  };

  // Get current configuration
  public func getLogConfig() : LogConfig {
    default_config
  };

  // Clear logs (no-op for module)
  public func clearLogs() {
    // No-op for module version
  };

  // Utility functions
  public func logLevelToText(level: LogLevel) : Text {
    switch (level) {
      case (#Debug) "DEBUG";
      case (#Info) "INFO";
      case (#Warning) "WARNING";
      case (#Error) "ERROR";
      case (#Critical) "CRITICAL";
    }
  };

  public func textToLogLevel(text: Text) : ?LogLevel {
    switch (text) {
      case ("DEBUG") ?#Debug;
      case ("INFO") ?#Info;
      case ("WARNING") ?#Warning;
      case ("ERROR") ?#Error;
      case ("CRITICAL") ?#Critical;
      case _ null;
    }
  };

  // Generate log entry JSON
  public func logEntryToJSON(entry: LogEntry) : Text {
    let userIdJSON = switch (entry.userId) {
      case (?userId) "\"" # userId # "\"";
      case null "null";
    };
    
    let requestIdJSON = switch (entry.requestId) {
      case (?requestId) "\"" # requestId # "\"";
      case null "null";
    };
    
    let metadataJSON = switch (entry.metadata) {
      case (?metadata) metadata; // Already JSON string
      case null "null";
    };

    "{\"level\":\"" # logLevelToText(entry.level) # 
    "\",\"message\":\"" # entry.message # 
    "\",\"timestamp\":" # Int.toText(entry.timestamp) # 
    ",\"component\":\"" # entry.component # 
    "\",\"userId\":" # userIdJSON # 
    ",\"requestId\":" # requestIdJSON # 
    ",\"metadata\":" # metadataJSON # "}"
  };

  // Generate logs JSON
  public func logsToJSON(entries: [LogEntry]) : Text {
    let logsArray = Array.map<LogEntry, Text>(entries, logEntryToJSON);
    let logsJSON = if (logsArray.size() > 0) {
      logsArray[0] # (if (logsArray.size() > 1) "," # logsArray[1] else "") #
      (if (logsArray.size() > 2) "," # logsArray[2] else "")
    } else { "" };
    "{\"logs\":[" # logsJSON # "]}"
  };
}
