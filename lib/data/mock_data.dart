class Employee {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String department;
  final String role;
  final String status;

  const Employee({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.department,
    required this.role,
    required this.status,
  });
}

class MockTracker {
  final String id;
  final String model;
  final String serial;
  final String category;
  final String status;

  const MockTracker({
    required this.id,
    required this.model,
    required this.serial,
    required this.category,
    required this.status,
  });
}

class LiveSession {
  final String id;
  final String employeeName;
  final String trackerId;
  final String startTime;
  final String elapsed;

  const LiveSession({
    required this.id,
    required this.employeeName,
    required this.trackerId,
    required this.startTime,
    required this.elapsed,
  });
}

class MockNotification {
  final String title;
  final String body;
  final String time;
  final bool unread;

  const MockNotification({
    required this.title,
    required this.body,
    required this.time,
    required this.unread,
  });
}

class UsageHistoryItem {
  final String trackerId;
  final String date;
  final String duration;
  final String status;

  const UsageHistoryItem({
    required this.trackerId,
    required this.date,
    required this.duration,
    required this.status,
  });
}

class MockData {
  static const employees = <Employee>[
    Employee(
      id: 'EMP-001',
      name: 'Ahmed Khan',
      email: 'ahmed@company.com',
      phone: '+92 300 1111111',
      department: 'Field Operations',
      role: 'Field Officer',
      status: 'Active',
    ),
    Employee(
      id: 'EMP-002',
      name: 'Sara Ali',
      email: 'sara@company.com',
      phone: '+92 300 2222222',
      department: 'Logistics',
      role: 'Delivery Lead',
      status: 'Active',
    ),
  ];

  static const trackers = <MockTracker>[
    MockTracker(
      id: 'TRK-101',
      model: 'GPS Pro X1',
      serial: 'SN-GPS-101',
      category: 'GPS',
      status: 'Available',
    ),
    MockTracker(
      id: 'TRK-102',
      model: 'Safety Kit S2',
      serial: 'SN-SF-102',
      category: 'Safety',
      status: 'In Use',
    ),
    MockTracker(
      id: 'TRK-103',
      model: 'Route Tracker R4',
      serial: 'SN-RT-103',
      category: 'GPS',
      status: 'Maintenance',
    ),
  ];

  static const liveSessions = <LiveSession>[
    LiveSession(
      id: 'SES-1001',
      employeeName: 'Ahmed Khan',
      trackerId: 'TRK-102',
      startTime: '08:15 AM',
      elapsed: '2h 34m',
    ),
  ];

  static const notifications = <MockNotification>[
    MockNotification(
      title: 'Tracker request pending',
      body: 'Ahmed Khan requested TRK-101.',
      time: '10 minutes ago',
      unread: true,
    ),
  ];

  static const usageHistory = <UsageHistoryItem>[
    UsageHistoryItem(
      trackerId: 'TRK-102',
      date: 'Dec 10, 2026',
      duration: '2h 34m',
      status: 'Completed',
    ),
    UsageHistoryItem(
      trackerId: 'TRK-101',
      date: 'Dec 9, 2026',
      duration: '1h 20m',
      status: 'Completed',
    ),
  ];

  static const topUsers = <Map<String, Object>>[
    {'name': 'Ahmed Khan', 'hours': 18.5},
    {'name': 'Sara Ali', 'hours': 14.0},
  ];
}
