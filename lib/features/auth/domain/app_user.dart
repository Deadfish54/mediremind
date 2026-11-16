enum UserRole { patient, caregiver }

/// Mirrors the users/{uid} Firestore document from the proposal's data model.
class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    this.language = 'bn',
    this.caregiverIds = const [],
    this.patientIds = const [],
  });

  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final String language;
  final List<String> caregiverIds;
  final List<String> patientIds;

  factory AppUser.fromJson(String uid, Map<String, dynamic> json) {
    return AppUser(
      uid: uid,
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      role: UserRole.values.byName(json['role'] as String? ?? 'patient'),
      language: json['language'] as String? ?? 'bn',
      caregiverIds: List<String>.from(json['caregiverIds'] as List? ?? const []),
      patientIds: List<String>.from(json['patientIds'] as List? ?? const []),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        'role': role.name,
        'language': language,
        'caregiverIds': caregiverIds,
        'patientIds': patientIds,
      };
}
