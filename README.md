# Voice Habit Assistant

A serverless AWS Lambda function that integrates with Amazon Connect to provide voice-based habit tracking. The system connects to a GCP Habit Tracker API to retrieve and display habit summaries via voice calls.

## 🎯 Features

- **Voice-Based Habit Summary**: Get personalized daily habit summaries via Amazon Connect voice calls
- **GCP API Integration**: Seamlessly connects to GCP Flow API for habit data
- **Firebase Authentication**: Uses JWT tokens for secure API authentication
- **Error Handling**: Graceful handling of API errors with user-friendly messages
- **Mock Data Fallback**: Provides mock data when API is unavailable

## 🏗️ Architecture

```
Amazon Connect (Voice Call)
    ↓
AWS Lambda Function
    ↓
GCP Flow API (Firebase Authenticated)
    ↓
Habit Summary Generation
    ↓
Amazon Connect (Voice Response)
```

📖 **For detailed architecture documentation, see [ARCHITECTURE.md](./ARCHITECTURE.md)**

## 📁 Project Structure

```
.
├── src/
│   ├── index.js                    # Lambda handler
│   └── __tests__/
│       └── index.test.js           # Unit tests
├── template.yaml                   # SAM template for deployment
├── connect-flow.json               # Amazon Connect inbound flow
├── outbound-flow.json              # Amazon Connect outbound flow
├── deploy.sh                       # Deployment script
├── deploy-complete.sh              # Complete deployment script
├── make-outbound-call.js          # Utility for making outbound calls
├── package.json                    # Node.js dependencies
├── samconfig.toml                  # SAM configuration
├── .env.example                    # Environment variables template
├── .gitignore                      # Git ignore rules
├── README.md                       # This file
└── ARCHITECTURE.md                 # Architecture documentation
```

## 🚀 Quick Start

### Prerequisites

- AWS Account with appropriate permissions
- AWS CLI installed and configured
- AWS SAM CLI installed (`pip install aws-sam-cli`)
- Node.js 18.x or later
- GCP Flow API credentials (Firebase service account)

### Installation

1. **Clone and install dependencies**:
   ```bash
   npm install
   ```

2. **Configure environment variables** in `template.yaml`:
   - `GCP_API_BASE_URL`: Your GCP Flow API base URL
   - `FIREBASE_PROJECT_ID`: Firebase project ID
   - `FIREBASE_PRIVATE_KEY`: Firebase private key (from service account)
   - `FIREBASE_CLIENT_EMAIL`: Firebase client email (from service account)
   - `USER_ID`: User ID for the habit tracker

3. **Deploy the application**:
   ```bash
   ./deploy.sh
   ```
   
   Or use the complete deployment script:
   ```bash
   ./deploy-complete.sh
   ```

4. **Set up Amazon Connect**:
   - Go to Amazon Connect console
   - Claim a phone number
   - Import contact flow from `connect-flow.json` or `outbound-flow.json`
   - Update Lambda function ARN in the contact flow
   - Assign the flow to your phone number

## 🔧 Configuration

### Environment Variables

The Lambda function requires these environment variables:

| Variable | Description | Required |
|----------|-------------|----------|
| `GCP_API_BASE_URL` | Base URL for GCP Flow API | Yes |
| `USER_ID` | User ID for habit tracking | Yes |
| `FIREBASE_PROJECT_ID` | Firebase project ID | Yes |
| `FIREBASE_PRIVATE_KEY` | Firebase private key | Yes |
| `FIREBASE_CLIENT_EMAIL` | Firebase client email | Yes |
| `USER_NAME` | Optional user name for personalization | No (default: "there") |
| `GCP_API_KEY` | GCP API key (if not using Firebase JWT) | No |

### GCP API Endpoints Used

The Lambda function calls these GCP Flow API endpoints:

- `GET /v1/flows?ownerId={userId}` - Get all habits/flows for a user
- `GET /v1/entries?flowId={flowId}&date={date}` - Get completion entries for a specific habit and date
- `GET /v1/activities/summary/{flowId}` - Get activity summary for a habit (optional)

## 📞 How It Works

1. **Inbound Call**: User calls the Amazon Connect phone number
2. **Lambda Invocation**: Connect invokes the Lambda function
3. **API Call**: Lambda fetches habit data from GCP Flow API using Firebase JWT authentication
4. **Summary Generation**: Lambda generates a personalized message based on completion status
5. **Voice Response**: Connect plays the message back to the user using text-to-speech

### Sample Response Messages

- **No habits**: "Hi {USER_NAME}, you don't have any habits set up yet. You can add some habits to start tracking your progress!"
- **All completed**: "Hi {USER_NAME}, congratulations! You've completed all {N} of your habits today. You're doing amazing!"
- **None completed**: "Hi {USER_NAME}, you have {N} habits to complete today. Let's get started!"
- **Partially completed**: "Hi {USER_NAME}, you've completed {X} of {N} habits today. You have {R} more to go. Keep it up!"

Note: `{USER_NAME}` is set via the `USER_NAME` environment variable (defaults to "there" if not set).

## 🧪 Testing

Run the test suite:

```bash
npm test
```

The tests cover:
- Successful API responses
- Error handling
- Zero habits scenario
- All habits completed scenario
- API failure scenarios

## 📝 Lambda Handler

The Lambda handler (`src/index.js`) exports a single function:

```javascript
exports.handler = async (event, context) => {
  // Returns habit summary message
  return {
    statusCode: 200,
    body: JSON.stringify({
      message: "...",
      habit_message: "..."
    })
  };
};
```

### Response Format

```json
{
  "statusCode": 200,
  "body": "{\"message\": \"...\", \"habit_message\": \"...\"}"
}
```

## 🔒 Security

- **Firebase JWT Authentication**: All GCP API calls use Firebase JWT tokens
- **Token Caching**: JWT tokens are cached and reused until expiry (1 hour)
- **Environment Variables**: Sensitive data stored in environment variables
- **IAM Roles**: Lambda uses IAM roles with least privilege permissions

## 🚀 Deployment

### Using Deployment Script

```bash
./deploy.sh
```

### Manual Deployment

```bash
# Build
sam build

# Deploy
sam deploy --guided
```

### Update SAM Config

Edit `samconfig.toml` to configure deployment settings.

## 📊 Monitoring

### CloudWatch Logs

Monitor Lambda execution logs:

```bash
aws logs tail /aws/lambda/VoiceHabitAssistant --follow
```

### Key Metrics to Monitor

- Lambda invocations
- Lambda errors
- Lambda duration
- API call success rate
- JWT token generation failures

## 🐛 Troubleshooting

### Common Issues

1. **"I'm having trouble accessing your habit data"**
   - Check Firebase credentials in environment variables
   - Verify GCP API base URL is correct
   - Check CloudWatch logs for specific errors

2. **Lambda function not invoked**
   - Verify Lambda ARN in Connect contact flow
   - Check Lambda permissions for Connect
   - Verify contact flow is assigned to phone number

3. **Authentication errors**
   - Verify Firebase private key format (should include `\n` characters)
   - Check Firebase client email matches service account
   - Ensure JWT token generation is working

4. **API connection errors**
   - Verify GCP API is accessible
   - Check network connectivity
   - Review API response format

## 🔄 Making Outbound Calls

Use the utility script to make outbound calls:

```bash
node make-outbound-call.js
```

Update the script with your:
- Connect instance ID
- Contact flow ID
- Destination phone number
- Source phone number

## 📚 Additional Resources

### Documentation
- [ARCHITECTURE.md](./ARCHITECTURE.md) - Detailed system architecture
- [.env.example](./.env.example) - Environment variables template

### External Documentation
- [AWS Lambda Documentation](https://docs.aws.amazon.com/lambda/)
- [Amazon Connect Documentation](https://docs.aws.amazon.com/connect/)
- [AWS SAM Documentation](https://docs.aws.amazon.com/serverless-application-model/)
- [Firebase Admin SDK](https://firebase.google.com/docs/admin/setup)

## 📄 License

MIT License

---

**Built with ❤️ using AWS Lambda, Amazon Connect, and GCP Flow API**
