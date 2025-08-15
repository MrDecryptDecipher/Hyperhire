// src/domain/auth_simple.mo - Simplified auth for assignment
import Result "mo:base/Result";
import Text "mo:base/Text";
import Time "mo:base/Time";
import Debug "mo:base/Debug";
import Int "mo:base/Int";

import Types "../models/types";
import CanDBClient "../store/candb_client";

module {
  public type AuthService = {
    dbClient: CanDBClient.CanDBClient;
  };

  // Create auth service
  public func createAuthService(dbClient: CanDBClient.CanDBClient) : AuthService {
    { dbClient = dbClient }
  };

  // Simplified signup function
  public func signup(service: AuthService, request: Types.SignupRequest) : async Types.ApiResponse<()> {
    try {
      // Check if user already exists
      switch (await service.dbClient.getUser(request.userId)) {
        case (?_) {
          return #Err({
            error = "User already exists";
            code = #USER_EXISTS;
          });
        };
        case null {};
      };

      // Create user with simple hash
      let user: Types.User = {
        userId = request.userId;
        name = request.name;
        salt = request.userId # "_salt";
        passwordHash = request.password # "_hash"; // Simplified for assignment
        createdAt = Time.now();
      };

      await service.dbClient.putUser(user);
      #Ok(())
    } catch (error) {
      Debug.print("Error during signup");
      #Err({
        error = "Internal server error";
        code = #BAD_REQUEST;
      })
    }
  };

  // Simplified login function
  public func login(service: AuthService, request: Types.LoginRequest) : async Types.ApiResponse<Types.AuthResponse> {
    try {
      // Get user
      switch (await service.dbClient.getUser(request.userId)) {
        case null {
          return #Err({
            error = "Invalid credentials";
            code = #UNAUTHORIZED;
          });
        };
        case (?user) {
          // Simple password check
          let expectedHash = request.password # "_hash";
          if (expectedHash != user.passwordHash) {
            return #Err({
              error = "Invalid credentials";
              code = #UNAUTHORIZED;
            });
          };

          // Generate simple token
          let token = "tok_" # user.userId # "_" # Int.toText(Time.now());
          let expiresAt = Time.now() + (Types.TOKEN_EXPIRY_HOURS * 3600 * 1000000000);

          // Store token
          let authToken: Types.AuthToken = {
            userId = user.userId;
            token = token;
            issuedAt = Time.now();
            expiresAt = expiresAt;
          };
          await service.dbClient.putToken(authToken);

          #Ok({
            token = token;
            expiresAt = expiresAt;
          })
        };
      }
    } catch (error) {
      Debug.print("Error during login");
      #Err({
        error = "Internal server error";
        code = #BAD_REQUEST;
      })
    }
  };

  // Validate token
  public func validateToken(service: AuthService, token: Text) : async ?Text {
    try {
      switch (await service.dbClient.getToken(token)) {
        case null null;
        case (?authToken) {
          if (authToken.expiresAt < Time.now()) {
            null
          } else {
            ?authToken.userId
          }
        };
      }
    } catch (error) {
      Debug.print("Error validating token");
      null
    }
  };
}
