import 'package:cloud_firestore/cloud_firestore.dart';

class Event {
  // Event type constants
  static const String eventType = 'event';
  static const String appointmentType = 'appointment';
  static const String deadlineType = 'deadline';

  // Required event fields
  final String eventId;
  final String title;
  final String type;
  final String location;
  final DateTime timeInfo;
  final String userId;

  // Optional reminder field
  final DateTime? reminderTime;

  // Constructor
  Event({
    required this.eventId,
    required this.title,
    required this.type,
    required this.location,
    required this.timeInfo,
    required this.userId,
    this.reminderTime,
  });

  // Convert an Event object to a Map for SQLite
  Map<String, dynamic> toMap() {
    return {
      'eventId': eventId,
      'title': title,
      'type': type,
      'location': location,
      'timeInfo': timeInfo.toUtc().toIso8601String(),
      'userId': userId,
      'reminderTime': reminderTime?.toUtc().toIso8601String(),
    };
  }

  // Convert a SQLite Map to an Event object
  factory Event.fromMap(Map<String, dynamic> map) {
    return Event(
      eventId: map['eventId'] as String,
      title: map['title'] as String,
      type: map['type'] as String,
      location: map['location'] as String,
      timeInfo: DateTime.parse(map['timeInfo'] as String).toLocal(),
      userId: map['userId'] as String,
      reminderTime: map['reminderTime'] == null
          ? null
          : DateTime.parse(map['reminderTime'] as String).toLocal(),
    );
  }

  // Convert an Event object to a Map for Firestore
  Map<String, dynamic> toFirestore() {
    return {
      'eventId': eventId,
      'title': title,
      'type': type,
      'location': location,
      'timeInfo': Timestamp.fromDate(timeInfo.toUtc()),
      'userId': userId,
      'reminderTime': reminderTime == null
          ? null
          : Timestamp.fromDate(reminderTime!.toUtc()),
    };
  }

  // Convert a Firestore Map to an Event object
  factory Event.fromFirestore(Map<String, dynamic> map) {
    return Event(
      eventId: map['eventId'] as String,
      title: map['title'] as String,
      type: map['type'] as String,
      location: map['location'] as String,
      timeInfo: (map['timeInfo'] as Timestamp).toDate().toLocal(),
      userId: map['userId'] as String,
      reminderTime: map['reminderTime'] == null
          ? null
          : (map['reminderTime'] as Timestamp).toDate().toLocal(),
    );
  }
}
