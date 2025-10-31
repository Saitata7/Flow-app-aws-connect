const { handler } = require('../index');

// Mock axios
jest.mock('axios');
const axios = require('axios');

// Mock jsonwebtoken
jest.mock('jsonwebtoken');
const jwt = require('jsonwebtoken');

describe('Voice Habit Assistant Handler', () => {
  beforeEach(() => {
    jest.clearAllMocks();
    
    // Mock JWT token generation
    jwt.sign.mockReturnValue('mock-jwt-token');
    
    // Mock axios to return successful responses by default
    axios.mockResolvedValue({
      data: {
        success: true,
        data: [
          { id: '1', title: 'Meditation', frequency: 'Daily' },
          { id: '2', title: 'Exercise', frequency: 'Daily' }
        ]
      }
    });
  });

  test('should return habit summary message when API succeeds', async () => {
    // Mock successful API responses
    axios
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: [
            { id: '1', title: 'Meditation', frequency: 'Daily' },
            { id: '2', title: 'Exercise', frequency: 'Daily' },
            { id: '3', title: 'Reading', frequency: 'Daily' }
          ]
        }
      })
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: [{ id: 'entry1', flowId: '1', date: new Date().toISOString().split('T')[0] }]
        }
      })
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: [{ id: 'entry2', flowId: '2', date: new Date().toISOString().split('T')[0] }]
        }
      })
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: []
        }
      });

    const event = {};
    const result = await handler(event, {});

    expect(result.statusCode).toBe(200);
    const body = JSON.parse(result.body);
    expect(body.message).toBeDefined();
    expect(body.habit_message).toBeDefined();
    expect(body.message).toContain('completed');
  });

  test('should handle zero habits', async () => {
    axios.mockResolvedValueOnce({
      data: {
        success: true,
        data: []
      }
    });

    const event = {};
    const result = await handler(event, {});

    expect(result.statusCode).toBe(200);
    const body = JSON.parse(result.body);
    expect(body.message).toContain("don't have any habits set up yet");
  });

  test('should handle all habits completed', async () => {
    const habits = [
      { id: '1', title: 'Meditation' },
      { id: '2', title: 'Exercise' }
    ];

    axios
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: habits
        }
      })
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: [{ id: 'entry1', flowId: '1' }]
        }
      })
      .mockResolvedValueOnce({
        data: {
          success: true,
          data: [{ id: 'entry2', flowId: '2' }]
        }
      });

    const event = {};
    const result = await handler(event, {});

    expect(result.statusCode).toBe(200);
    const body = JSON.parse(result.body);
    expect(body.message).toContain('completed all');
    expect(body.message).toContain('amazing');
  });

  test('should handle API errors gracefully', async () => {
    axios.mockRejectedValueOnce(new Error('API Error'));

    const event = {};
    const result = await handler(event, {});

    expect(result.statusCode).toBe(200);
    const body = JSON.parse(result.body);
    expect(body.message).toContain('trouble accessing');
    expect(body.message).toContain('try again later');
  });

  test('should use mock data when API fails', async () => {
    axios.mockRejectedValueOnce(new Error('API Error'));

    const event = {};
    const result = await handler(event, {});

    expect(result.statusCode).toBe(200);
    const body = JSON.parse(result.body);
    expect(body.message).toBeDefined();
  });

  test('should return error message in correct format', async () => {
    axios.mockRejectedValueOnce(new Error('Network Error'));

    const event = {};
    const result = await handler(event, {});

    expect(result.statusCode).toBe(200);
    expect(result.body).toBeDefined();
    const body = JSON.parse(result.body);
    expect(body).toHaveProperty('message');
    expect(body).toHaveProperty('habit_message');
    expect(body.message).toBe(body.habit_message);
  });
});
