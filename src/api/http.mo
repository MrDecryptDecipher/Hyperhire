// src/api/http.mo - HTTP entrypoint for Airbnb backend
import Debug "mo:base/Debug";
import Text "mo:base/Text";
import Blob "mo:base/Blob";
import Iter "mo:base/Iter";

import Router "./router2";

actor {
  // HTTP types
  public type HeaderField = (Text, Text);

  public type HttpRequest = {
    method: Text;
    url: Text;
    headers: [HeaderField];
    body: Blob;
  };

  public type HttpResponse = {
    status_code: Nat16;
    headers: [HeaderField];
    body: Blob;
    streaming_strategy: ?StreamingStrategy;
  };

  public type StreamingStrategy = {
    #Callback: {
      callback: Text;
      token: Text;
    };
  };

  // Simple in-memory storage for demonstration
  private var initialized = false;

  public func http_request(req: HttpRequest) : async HttpResponse {
    // Read-only GET endpoints
    Debug.print("Incoming HTTP Query: " # req.url);
    await Router.handleQuery(req)
  };

  public func http_request_update(req: HttpRequest) : async HttpResponse {
    // POST/PUT/DELETE endpoints (mutations) and complex queries
    Debug.print("Incoming HTTP Update: " # req.url);
    return await Router.handleUpdate(req);
  };
}
