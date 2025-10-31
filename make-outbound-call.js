const AWS = require('aws-sdk');

// Load environment variables from .env file if available
require('dotenv').config();

// Get configuration from environment variables
const REGION = process.env.AWS_REGION || process.env.AWS_DEFAULT_REGION || 'us-east-1';
const CONNECT_INSTANCE_ID = process.env.CONNECT_INSTANCE_ID;
const CONTACT_FLOW_ID = process.env.CONNECT_CONTACT_FLOW_ID;
const DESTINATION_PHONE = process.env.DESTINATION_PHONE_NUMBER;
const SOURCE_PHONE = process.env.SOURCE_PHONE_NUMBER;

// Validate required environment variables
if (!CONNECT_INSTANCE_ID || !CONTACT_FLOW_ID || !DESTINATION_PHONE || !SOURCE_PHONE) {
  console.error('❌ Missing required environment variables:');
  console.error('   CONNECT_INSTANCE_ID:', CONNECT_INSTANCE_ID ? '✅' : '❌');
  console.error('   CONNECT_CONTACT_FLOW_ID:', CONTACT_FLOW_ID ? '✅' : '❌');
  console.error('   DESTINATION_PHONE_NUMBER:', DESTINATION_PHONE ? '✅' : '❌');
  console.error('   SOURCE_PHONE_NUMBER:', SOURCE_PHONE ? '✅' : '❌');
  console.error('\nPlease set these in your environment or .env file');
  process.exit(1);
}

// Initialize AWS services
const connect = new AWS.Connect({ region: REGION });

async function makeOutboundCall() {
  try {
    console.log('🚀 Initiating outbound call to Voice Habit Assistant...');
    console.log(`📍 Region: ${REGION}`);
    console.log(`📞 Instance ID: ${CONNECT_INSTANCE_ID}`);
    console.log(`📋 Contact Flow ID: ${CONTACT_FLOW_ID}`);
    console.log(`📱 To: ${DESTINATION_PHONE}`);
    console.log(`📞 From: ${SOURCE_PHONE}`);
    
    // Make an outbound call using Amazon Connect
    const params = {
      InstanceId: CONNECT_INSTANCE_ID,
      ContactFlowId: CONTACT_FLOW_ID,
      DestinationPhoneNumber: DESTINATION_PHONE,
      SourcePhoneNumber: SOURCE_PHONE,
      QueueId: null,
      Attributes: {
        'speechText': process.env.OUTBOUND_MESSAGE || 'Hello! This is your Voice Habit Assistant calling. What would you like to do with your habits today?'
      }
    };

    const result = await connect.startOutboundVoiceContact(params).promise();
    console.log('✅ Outbound call initiated successfully!');
    console.log('📞 Call ID:', result.ContactId);
    console.log('📱 Calling:', DESTINATION_PHONE);
    console.log('📞 From:', SOURCE_PHONE);
    
  } catch (error) {
    console.error('❌ Error making outbound call:', error);
  }
}

makeOutboundCall();
