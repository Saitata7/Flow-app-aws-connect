# Voice Habit Assistant - Architecture Documentation

## 📋 Table of Contents

1. [System Overview](#system-overview)
2. [High-Level Architecture](#high-level-architecture)
3. [Component Architecture](#component-architecture)
4. [Data Flow](#data-flow)
5. [Security Architecture](#security-architecture)
6. [Integration Points](#integration-points)
7. [Deployment Architecture](#deployment-architecture)
8. [Scalability & Performance](#scalability--performance)

## System Overview

The Voice Habit Assistant is a serverless voice-enabled application that provides users with personalized habit summaries through Amazon Connect voice calls. The system integrates AWS services with a GCP-based habit tracking API to deliver a seamless voice experience.

### Key Characteristics

- **Serverless**: Built entirely on AWS Lambda for automatic scaling
- **Voice-First**: Amazon Connect for telephony infrastructure
- **API Integration**: GCP Flow API for habit data
- **Secure**: Firebase JWT authentication for API calls
- **Resilient**: Error handling with graceful fallbacks

## High-Level Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        User Phone Call                           │
└──────────────────────────┬──────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────────────┐
│                    Amazon Connect                                │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │              Contact Flow (connect-flow.json)            │   │
│  │  1. Play Welcome Message                                │   │
│  │  2. Invoke Lambda Function                               │   │
│  │  3. Play Lambda Response                                 │   │
│  └──────────────────────────────────────────────────────────┘   │
└──────────────────────────┬──────────────────────────────────────┘
                           │
                           │ Invoke (Synchronous)
                           ▼
┌─────────────────────────────────────────────────────────────────┐
│                    AWS Lambda Function                           │
│              (VoiceHabitAssistant)                              │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │  Handler: index.handler                                  │   │
│  │  ┌────────────────────────────────────────────────────┐  │   │
│  │  │ VoiceHabitAssistant Class                         │  │   │
│  │  │  • getFirebaseJWT() - Generate JWT token          │  │   │
│  │  │  • callGCPAPI() - Make authenticated API calls     │  │   │
│  │  │  • getHabitSummary() - Fetch habit data            │  │   │
│  │  │  • generateHabitMessage() - Create response       │  │   │
│  │  └────────────────────────────────────────────────────┘  │   │
│  └──────────────────────────────────────────────────────────┘   │
└──────────────────────────┬──────────────────────────────────────┘
                           │
                           │ HTTPS + Firebase JWT
                           ▼
┌─────────────────────────────────────────────────────────────────┐
│                    GCP Flow API                                  │
│              (Cloud Run Service)                                 │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │  Endpoints:                                             │   │
│  │  • GET /v1/flows?ownerId={userId}                       │   │
│  │  • GET /v1/entries?flowId={id}&date={date}              │   │
│  └──────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
```

## Component Architecture

### 1. Amazon Connect

**Purpose**: Telephony infrastructure and voice interface

**Components**:
- **Connect Instance**: Manages phone numbers and routing
- **Contact Flows**: Define call routing and interaction logic
  - `connect-flow.json`: Inbound call flow
  - `outbound-flow.json`: Outbound call flow
- **Text-to-Speech**: Amazon Polly (via Connect) converts text responses to speech

**Flow Steps**:
1. Call received/initiated
2. Welcome message played
3. Lambda function invoked
4. Response text played via TTS
5. Call ended or looped back

### 2. AWS Lambda Function

**Purpose**: Core business logic and API integration

**Runtime**: Node.js 18.x
**Timeout**: 30 seconds
**Memory**: Default (128MB)

**Class Structure**:
```
VoiceHabitAssistant
├── constructor()
│   └── Initialize JWT token cache
├── getFirebaseJWT()
│   └── Generate/cache Firebase JWT token (1-hour expiry)
├── callGCPAPI(endpoint, method, data)
│   └── Make authenticated HTTPS requests
├── getHabitSummary()
│   ├── Fetch user's habits/flows
│   ├── Check completion status for today
│   └── Return summary with counts
└── generateHabitMessage(habitData)
    └── Create personalized text message
```

**Handler Function**:
- Entry point: `exports.handler(event, context)`
- Returns: `{ statusCode, body: { message, habit_message } }`

### 3. GCP Flow API

**Purpose**: Habit tracking data source

**Authentication**: Firebase JWT tokens
**Base URL**: Configured via `GCP_API_BASE_URL`

**API Endpoints**:

| Endpoint | Method | Purpose |
|----------|--------|---------|
| `/v1/flows?ownerId={userId}` | GET | Retrieve all habits for a user |
| `/v1/entries?flowId={id}&date={date}` | GET | Check if habit was completed on a date |

**Response Format**:
```json
{
  "success": true,
  "data": [
    {
      "id": "flow-123",
      "title": "Meditation",
      "frequency": "Daily"
    }
  ]
}
```

## Data Flow

### Inbound Call Flow

```
1. User dials Connect phone number
   │
   ▼
2. Connect receives call → Routes to Contact Flow
   │
   ▼
3. Contact Flow plays welcome message
   │
   ▼
4. Contact Flow invokes Lambda function
   │
   ├─→ Lambda handler receives event
   │   │
   │   ├─→ Generate Firebase JWT (if needed)
   │   │   │
   │   │   └─→ JWT cached for 1 hour
   │   │
   │   ├─→ Call GCP API: GET /v1/flows?ownerId={userId}
   │   │   │
   │   │   └─→ Returns list of habits
   │   │
   │   ├─→ For each habit: GET /v1/entries?flowId={id}&date={today}
   │   │   │
   │   │   └─→ Count completed habits
   │   │
   │   ├─→ Generate personalized message
   │   │
   │   └─→ Return { message, habit_message }
   │
   ▼
5. Contact Flow receives Lambda response
   │
   ▼
6. Connect plays message via Text-to-Speech (Joanna voice)
   │
   ▼
7. Call ends
```

### JWT Token Flow

```
Lambda Cold Start / Token Expired
   │
   ├─→ Read FIREBASE_PRIVATE_KEY from environment
   │
   ├─→ Create JWT payload:
   │   • iss: FIREBASE_CLIENT_EMAIL
   │   • sub: FIREBASE_CLIENT_EMAIL
   │   • aud: Firebase Identity Toolkit
   │   • iat: current timestamp
   │   • exp: current + 3600 seconds
   │   • uid: USER_ID
   │
   ├─→ Sign with RS256 algorithm
   │
   └─→ Cache token in memory (class instance)
   
Subsequent API Calls
   │
   ├─→ Check if cached token exists and not expired
   │
   ├─→ If valid: Use cached token
   │
   └─→ If expired/missing: Generate new token
```

## Security Architecture

### Authentication & Authorization

```
┌─────────────────────────────────────────────────────────┐
│              Security Layers                             │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  1. AWS IAM                                              │
│     • Lambda execution role                              │
│     • Connect → Lambda invoke permission                │
│     • Least privilege principle                         │
│                                                           │
│  2. Environment Variables                                │
│     • Sensitive data stored in Lambda environment       │
│     • Not hardcoded in source code                       │
│     • Managed via SAM/CloudFormation parameters         │
│                                                           │
│  3. Firebase JWT Authentication                         │
│     • RSA256 signed tokens                               │
│     • 1-hour expiration                                 │
│     • Token caching reduces API calls                   │
│     • Private key never exposed in logs                 │
│                                                           │
│  4. HTTPS/TLS                                            │
│     • All API calls over HTTPS                           │
│     • End-to-end encryption                              │
│                                                           │
└─────────────────────────────────────────────────────────┘
```

### Secret Management

**Firebase Credentials**:
- Stored as Lambda environment variables
- Set via SAM template parameters
- Never logged or exposed in responses

**JWT Token**:
- Generated at runtime from private key
- Cached in Lambda memory (not persisted)
- Automatically refreshed on expiry

**AWS Credentials**:
- Managed via IAM roles
- No access keys in code
- Rotated by AWS automatically

## Integration Points

### Amazon Connect → Lambda

**Integration Type**: Synchronous invocation

**Event Structure**:
```json
{
  "Details": {
    "ContactData": {
      "CustomerEndpoint": {
        "Address": "+1234567890",
        "Type": "TELEPHONE_NUMBER"
      }
    }
  }
}
```

**Response Structure**:
```json
{
  "statusCode": 200,
  "body": {
    "message": "Hi there, you've completed 3 of 5 habits...",
    "habit_message": "Hi there, you've completed 3 of 5 habits..."
  }
}
```

**Configuration**:
- Lambda Permission: Allows `connect.amazonaws.com` to invoke
- Timeout: 30 seconds
- Error Handling: Contact flow handles ServiceError

### Lambda → GCP Flow API

**Integration Type**: REST API over HTTPS

**Authentication**:
```
Authorization: Bearer {Firebase_JWT_Token}
Content-Type: application/json
```

**Request Example**:
```javascript
GET https://{GCP_API_BASE_URL}/v1/flows?ownerId={USER_ID}
Headers:
  Authorization: Bearer eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9...
```

**Error Handling**:
- Network errors: Returns mock data
- Authentication errors: Logged, returns error message
- API errors: Gracefully handled with user-friendly messages

## Deployment Architecture

### AWS SAM Template Structure

```
┌─────────────────────────────────────────────────────────┐
│              CloudFormation Stack                        │
│              (voice-habit-assistant)                     │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  Resources:                                              │
│  ┌──────────────────────────────────────────────────┐   │
│  │ VoiceHabitLambda                                 │   │
│  │  • CodeUri: src/                                 │   │
│  │  • Handler: index.handler                        │   │
│  │  • Runtime: nodejs18.x                            │   │
│  │  • Timeout: 30s                                   │   │
│  │  • Environment Variables                          │   │
│  └──────────────────────────────────────────────────┘   │
│                                                           │
│  ┌──────────────────────────────────────────────────┐   │
│  │ ConnectInstance                                   │   │
│  │  • IdentityManagementType: CONNECT_MANAGED       │   │
│  │  • InboundCallsEnabled: true                     │   │
│  │  • OutboundCallsEnabled: false                     │   │
│  └──────────────────────────────────────────────────┘   │
│                                                           │
│  ┌──────────────────────────────────────────────────┐   │
│  │ ConnectContactFlow                                │   │
│  │  • Embedded JSON flow definition                  │   │
│  │  • References Lambda ARN                          │   │
│  └──────────────────────────────────────────────────┘   │
│                                                           │
│  ┌──────────────────────────────────────────────────┐   │
│  │ LambdaInvokePermission                           │   │
│  │  • Principal: connect.amazonaws.com              │   │
│  │  • Action: lambda:InvokeFunction                │   │
│  └──────────────────────────────────────────────────┘   │
│                                                           │
└─────────────────────────────────────────────────────────┘
```

### Deployment Process

```
1. Source Code
   │
   ├─→ npm install (dependencies)
   │
   ▼
2. SAM Build
   │
   ├─→ Package Lambda function code
   │
   ├─→ Bundle dependencies
   │
   └─→ Create deployment artifacts
   │
   ▼
3. SAM Deploy
   │
   ├─→ Upload to S3 bucket
   │
   ├─→ Create/Update CloudFormation stack
   │
   ├─→ Deploy Lambda function
   │
   ├─→ Create Connect instance
   │
   ├─→ Create contact flow
   │
   └─→ Set up IAM permissions
   │
   ▼
4. Manual Configuration (Post-Deploy)
   │
   ├─→ Claim phone number in Connect console
   │
   ├─→ Assign contact flow to phone number
   │
   └─→ Test voice calls
```

### Environment Configuration

**Parameters** (set during deployment):
- `GCPApiBaseUrl`: GCP API endpoint
- `UserId`: User identifier
- `FirebaseProjectId`: Firebase project ID
- `FirebasePrivateKey`: Firebase private key
- `FirebaseClientEmail`: Firebase service account email
- `UserName`: Optional personalization name

**Environment Variables** (set in Lambda):
All parameters are passed as Lambda environment variables for runtime access.

## Scalability & Performance

### Auto-Scaling

**Lambda Function**:
- Automatically scales based on incoming requests
- Concurrent executions: Default limit (1000)
- Cold start mitigation: JWT token caching reduces latency

**Amazon Connect**:
- Handles multiple concurrent calls
- No manual scaling required
- Cloud-based telephony infrastructure

### Performance Optimizations

1. **JWT Token Caching**
   - Token cached in Lambda memory
   - Reused across invocations within same container
   - Reduces token generation overhead

2. **Parallel API Calls**
   - Habit completion checks could be parallelized (future enhancement)
   - Current: Sequential calls (acceptable for small habit counts)

3. **Error Resilience**
   - Mock data fallback prevents complete failure
   - Graceful error messages maintain user experience

### Limitations & Considerations

**Lambda**:
- Cold start: ~500ms - 2s (first invocation)
- Timeout: 30 seconds max
- Memory: Configurable (default 128MB sufficient)

**Connect**:
- Phone number availability varies by region
- Cost: Pay per minute for calls
- Regional restrictions may apply

**GCP API**:
- Rate limiting: Depends on API configuration
- Network latency: Varies by region
- Timeout: Should complete within Lambda timeout

## Monitoring & Observability

### CloudWatch Metrics

**Lambda Metrics**:
- `Invocations`: Number of function calls
- `Errors`: Failed invocations
- `Duration`: Execution time
- `Throttles`: Rate limiting events

**Connect Metrics**:
- Call volume
- Average call duration
- Abandon rate
- Service level

### Logging

**Lambda Logs**:
- All API calls logged
- JWT token generation logged (not token itself)
- Error details logged for debugging

**Log Locations**:
- Lambda: `/aws/lambda/VoiceHabitAssistant`
- Connect: Contact trace records in Connect console

## Future Enhancements

### Potential Improvements

1. **Caching Layer**
   - Add DynamoDB for habit data caching
   - Reduce API calls during peak times

2. **Parallel Processing**
   - Parallelize habit completion checks
   - Reduce overall latency

3. **Advanced Voice Features**
   - Voice command processing for habit management
   - Natural language understanding integration

4. **Multi-User Support**
   - Identify caller and fetch their specific habits
   - Support multiple users on same phone number

5. **Analytics**
   - Track call patterns
   - Monitor habit completion trends

---

**Last Updated**: October 2024
**Version**: 1.0

