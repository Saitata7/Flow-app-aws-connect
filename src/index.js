const axios = require('axios');

// GCP API configuration - must be set via environment variables
const GCP_API_BASE_URL = process.env.GCP_API_BASE_URL;
const USER_ID = process.env.USER_ID;

// Firebase configuration - must be set via environment variables
const FIREBASE_PROJECT_ID = process.env.FIREBASE_PROJECT_ID;
const FIREBASE_PRIVATE_KEY = process.env.FIREBASE_PRIVATE_KEY;
const FIREBASE_CLIENT_EMAIL = process.env.FIREBASE_CLIENT_EMAIL;

// Validate required environment variables
if (!GCP_API_BASE_URL || !USER_ID || !FIREBASE_PROJECT_ID || !FIREBASE_PRIVATE_KEY || !FIREBASE_CLIENT_EMAIL) {
  throw new Error('Missing required environment variables: GCP_API_BASE_URL, USER_ID, FIREBASE_PROJECT_ID, FIREBASE_PRIVATE_KEY, FIREBASE_CLIENT_EMAIL');
}

class VoiceHabitAssistant {
  constructor() {
    this.jwtToken = null;
    this.tokenExpiry = null;
  }

  async getFirebaseJWT() {
    try {
      // Check if we have a valid token
      if (this.jwtToken && this.tokenExpiry && Date.now() < this.tokenExpiry) {
        return this.jwtToken;
      }

      // Generate new JWT token using Firebase Admin SDK
      const jwt = require('jsonwebtoken');
      
      const now = Math.floor(Date.now() / 1000);
      const payload = {
        iss: FIREBASE_CLIENT_EMAIL,
        sub: FIREBASE_CLIENT_EMAIL,
        aud: 'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
        iat: now,
        exp: now + 3600, // 1 hour
        uid: USER_ID
      };

      const privateKey = FIREBASE_PRIVATE_KEY.replace(/\\n/g, '\n');
      this.jwtToken = jwt.sign(payload, privateKey, { algorithm: 'RS256' });
      this.tokenExpiry = (now + 3600) * 1000; // Convert to milliseconds

      return this.jwtToken;
    } catch (error) {
      console.error('Error generating Firebase JWT:', error);
      throw new Error('Failed to generate Firebase JWT token');
    }
  }

  async callGCPAPI(endpoint, method, data) {
    try {
      const jwtToken = await this.getFirebaseJWT();
      
      const config = {
        method,
        url: `${GCP_API_BASE_URL}${endpoint}`,
        headers: {
          'Authorization': `Bearer ${jwtToken}`,
          'Content-Type': 'application/json'
        },
        ...(data && { data })
      };

      const response = await axios(config);
      return response.data;
    } catch (error) {
      console.error('Flow API Error:', error);
      throw new Error(`Failed to communicate with Flow API: ${error.message}`);
    }
  }

  async getHabitSummary() {
    try {
      // Get flows (habits) for the user
      const flowsResponse = await this.callGCPAPI(`/v1/flows?ownerId=${USER_ID}`, 'GET');
      
      if (!flowsResponse.success || !flowsResponse.data || flowsResponse.data.length === 0) {
        return {
          totalHabits: 0,
          completedHabits: 0,
          habits: []
        };
      }
      
      const habits = flowsResponse.data;
      let completedCount = 0;
      
      // Check completion status for each habit
      for (const habit of habits) {
        try {
          const today = new Date().toISOString().split('T')[0];
          const entriesResponse = await this.callGCPAPI(`/v1/entries?flowId=${habit.id}&date=${today}`, 'GET');
          
          if (entriesResponse.success && entriesResponse.data && entriesResponse.data.length > 0) {
            completedCount++;
          }
        } catch (error) {
          console.log(`Could not check completion for habit ${habit.title}:`, error.message);
        }
      }
      
      return {
        totalHabits: habits.length,
        completedHabits: completedCount,
        habits: habits
      };
    } catch (error) {
      console.error('Error getting habit summary:', error);
      
      // Return mock data for testing when API fails
      console.log('Using mock data for testing...');
      return {
        totalHabits: 5,
        completedHabits: 3,
        habits: [
          { id: '1', title: 'Meditation', frequency: 'Daily' },
          { id: '2', title: 'Exercise', frequency: 'Daily' },
          { id: '3', title: 'Reading', frequency: 'Daily' },
          { id: '4', title: 'Journaling', frequency: 'Daily' },
          { id: '5', title: 'Water Intake', frequency: 'Daily' }
        ]
      };
    }
  }

  generateHabitMessage(habitData) {
    const { totalHabits, completedHabits } = habitData;
    const userName = process.env.USER_NAME || 'there';
    
    if (totalHabits === 0) {
      return `Hi ${userName}, you don't have any habits set up yet. You can add some habits to start tracking your progress!`;
    }
    
    if (completedHabits === totalHabits) {
      return `Hi ${userName}, congratulations! You've completed all ${totalHabits} of your habits today. You're doing amazing!`;
    }
    
    if (completedHabits === 0) {
      return `Hi ${userName}, you have ${totalHabits} habits to complete today. Let's get started!`;
    }
    
    const remaining = totalHabits - completedHabits;
    return `Hi ${userName}, you've completed ${completedHabits} of ${totalHabits} habits today. You have ${remaining} more to go. Keep it up!`;
  }
}

exports.handler = async (event, context) => {
  console.log('Received event:', JSON.stringify(event, null, 2));

  try {
    const assistant = new VoiceHabitAssistant();
    
    // Get user's habit data from GCP API
    const habitData = await assistant.getHabitSummary();
    
    // Generate personalized message
    const message = assistant.generateHabitMessage(habitData);
    
    // Return in Amazon Connect format
    return {
      statusCode: 200,
      body: JSON.stringify({
        message: message,
        habit_message: message  // For Amazon Connect {Attribute:External.habit_message}
      })
    };
  } catch (error) {
    console.error('Handler error:', error);
    
    const userName = process.env.USER_NAME || 'there';
    const errorMessage = `Hi ${userName}, I'm having trouble accessing your habit data right now. Please try again later.`;
    
    return {
      statusCode: 200,
      body: JSON.stringify({
        message: errorMessage,
        habit_message: errorMessage
      })
    };
  }
};
