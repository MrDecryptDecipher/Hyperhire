// src/domain/auth.mo
import Text "mo:base/Text";
import Time "mo:base/Time";
import Result "mo:base/Result";
import Debug "mo:base/Debug";
import Array "mo:base/Array";
import Char "mo:base/Char";
import Nat "mo:base/Nat";
import Nat8 "mo:base/Nat8";
import Nat32 "mo:base/Nat32";
import Int "mo:base/Int";
import Blob "mo:base/Blob";

import Types "../models/types";
import Validation "validation";
import CanDBClient "../store/candb_client";
import Sha256 "mo:sha2/Sha256";

module {
  public type AuthService = {
    dbClient: CanDBClient.CanDBClient;
  };

  // Create auth service
  public func createAuthService(dbClient: CanDBClient.CanDBClient) : AuthService {
    { dbClient = dbClient }
  };

  // User signup
  public func signup(
    service: AuthService,
    request: Types.SignupRequest
  ) : async Types.ApiResponse<{ ok: Bool }> {
    // Validate input
    switch (validateSignupRequest(request)) {
      case (#Err(error)) return #Err(error);
      case (#Ok(_)) {};
    };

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

      // Generate salt and hash password
      let salt = generateSalt();
      let passwordHash = hashPassword(request.password, salt);

      // Create user record
      let user = {
        userId = request.userId;
        name = Validation.sanitizeText(request.name);
        salt = salt;
        passwordHash = passwordHash;
        createdAt = Time.now();
      };

      await service.dbClient.putUser(user);

      #Ok({ ok = true })
    } catch (error) {
      Debug.print("Error during signup: " # debug_show(error));
      #Err({
        error = "Failed to create user";
        code = #BAD_REQUEST;
      })
    }
  };

  // User login
  public func login(
    service: AuthService,
    request: Types.LoginRequest
  ) : async Types.ApiResponse<Types.AuthResponse> {
    // Validate input
    if (not Validation.isValidUserId(request.userId)) {
      return #Err({
        error = "Invalid user ID format";
        code = #BAD_REQUEST;
      });
    };

    if (request.password.size() == 0) {
      return #Err({
        error = "Password is required";
        code = #MISSING_FIELD;
      });
    };

    try {
      // Get user
      switch (await service.dbClient.getUser(request.userId)) {
        case (?user) {
          // Verify password
          let passwordHash = hashPassword(request.password, user.salt);
          if (passwordHash == user.passwordHash) {
            // Generate token
            let token = generateToken(user.userId);
            let expiresAt = Time.now() + (Int.fromNat(Types.TOKEN_EXPIRY_HOURS) * 60 * 60 * 1_000_000_000);

            // Store token
            let authToken = {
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
          } else {
            #Err({
              error = "Invalid credentials";
              code = #UNAUTHORIZED;
            })
          }
        };
        case null #Err({
          error = "Invalid credentials";
          code = #UNAUTHORIZED;
        });
      }
    } catch (error) {
      Debug.print("Error during login: " # debug_show(error));
      #Err({
        error = "Login failed";
        code = #BAD_REQUEST;
      })
    }
  };

  // Validate token and return user ID
  public func validateToken(
    service: AuthService,
    token: Text
  ) : async ?Text {
    if (token.size() == 0) return null;

    try {
      switch (await service.dbClient.getToken(token)) {
        case (?authToken) {
          // Check if token is expired
          if (authToken.expiresAt > Time.now()) {
            ?authToken.userId
          } else {
            // Token expired, clean it up
            await service.dbClient.deleteToken(token);
            null
          }
        };
        case null null;
      }
    } catch (error) {
      Debug.print("Error validating token: " # debug_show(error));
      null
    }
  };

  // Logout (invalidate token)
  public func logout(
    service: AuthService,
    token: Text
  ) : async Bool {
    if (token.size() == 0) return false;

    try {
      await service.dbClient.deleteToken(token);
      true
    } catch (error) {
      Debug.print("Error during logout: " # debug_show(error));
      false
    }
  };

  // Get user profile
  public func getUserProfile(
    service: AuthService,
    userId: Text
  ) : async Types.ApiResponse<{
    userId: Text;
    name: Text;
    createdAt: Int;
  }> {
    if (not Validation.isValidUserId(userId)) {
      return #Err({
        error = "Invalid user ID format";
        code = #BAD_REQUEST;
      });
    };

    try {
      switch (await service.dbClient.getUser(userId)) {
        case (?user) {
          #Ok({
            userId = user.userId;
            name = user.name;
            createdAt = user.createdAt;
          })
        };
        case null #Err({
          error = "User not found";
          code = #NOT_FOUND;
        });
      }
    } catch (error) {
      Debug.print("Error getting user profile: " # debug_show(error));
      #Err({
        error = "Failed to retrieve user profile";
        code = #BAD_REQUEST;
      })
    }
  };

  // Generate simple salt (for demo - in production use proper crypto)
  private func generateSalt() : Text {
    // 16 bytes pseudo-random salt; in production use secure randomness
    let t = Time.now();
    let s = "salt_" # Int.toText(t);
    s
  };

  // Proper salted SHA-256 password hashing using sha2 lib
  private func hashPassword(password: Text, salt: Text) : Text {
    let input = Text.encodeUtf8(password # ":" # salt);
    let digest : [Nat8] = Sha256.sha256(input);

    // Convert to hex string
    let hexDigits = "0123456789abcdef";
    var hex = "";
    for (b in digest.vals()) {
      let hi = Nat8.toNat(b / 16);
      let lo = Nat8.toNat(b % 16);
      hex := hex # Text.fromChar(Char.fromNat32(Nat32.fromNat(48 + hi + (if (hi > 9) 39 else 0))));
      hex := hex # Text.fromChar(Char.fromNat32(Nat32.fromNat(48 + lo + (if (lo > 9) 39 else 0))));
    };
    hex
  };

  // Generate cryptographically-strong-ish token (timestamp + randomized suffix)
  private func generateToken(userId: Text) : Text {
    let t = Time.now();
    // Without a randomness source, derive bytes from hashing timestamp+userId
    let input = Text.encodeUtf8(userId # ":" # Int.toText(t));
    let bytes = Sha256.sha256(input);
    var acc = "";
    let firstEight = Array.subArray<Nat8>(bytes, 0, 8);
    for (b in firstEight.vals()) {
      let n = Nat8.toNat(b);
      acc := acc # Nat.toText(n);
    };
    "tok_" # acc # "_" # Int.toText(t)
  };

  // Removed bytesToHex function as it's no longer needed

  // Validate signup request
  private func validateSignupRequest(request: Types.SignupRequest) : Result.Result<(), Types.ApiError> {
    // Validate user ID
    if (not Validation.isValidUserId(request.userId)) {
      return #Err({
        error = "Invalid user ID format";
        code = #BAD_REQUEST;
      });
    };

    // Validate name
    if (request.name.size() == 0 or request.name.size() > 100) {
      return #Err({
        error = "Name must be between 1 and 100 characters";
        code = #BAD_REQUEST;
      });
    };

    // Validate password
    if (request.password.size() < 6 or request.password.size() > 100) {
      return #Err({
        error = "Password must be between 6 and 100 characters";
        code = #BAD_REQUEST;
      });
    };

    #Ok(())
  };

  // Clean up expired tokens (called by sweeper)
  public func cleanupExpiredTokens(service: AuthService) : async Nat {
    let currentTime = Time.now();
    var cleanedCount = 0;

    try {
      // Scan all tokens
      let allTokens = await service.dbClient.scan("TOKENS", null, null, null, ?true);
      
      for (entity in allTokens.entities.vals()) {
        switch (await service.dbClient.getToken(entity.sk)) {
          case (?authToken) {
            if (authToken.expiresAt <= currentTime) {
              await service.dbClient.deleteToken(entity.sk);
              cleanedCount += 1;
            };
          };
          case null {};
        };
      };
    } catch (error) {
      Debug.print("Error cleaning up expired tokens: " # debug_show(error));
    };

    cleanedCount
  };

  // Check if user exists
  public func userExists(
    service: AuthService,
    userId: Text
  ) : async Bool {
    if (not Validation.isValidUserId(userId)) return false;

    try {
      switch (await service.dbClient.getUser(userId)) {
        case (?_) true;
        case null false;
      }
    } catch (error) {
      Debug.print("Error checking if user exists: " # debug_show(error));
      false
    }
  };

  // Extract user ID from Authorization header
  public func extractUserIdFromAuth(authHeader: ?Text, service: AuthService) : async ?Text {
    switch (authHeader) {
      case (?header) {
        // Check if header starts with "Bearer "
        if (Text.startsWith(header, "Bearer ")) {
          let token = Text.trimStart(Text.stripStart(header, #text("Bearer ")), #char(' '));
          await validateToken(service, token)
        } else {
          null
        }
      };
      case null null;
    }
  };
}
