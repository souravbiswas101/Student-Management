/// Teacher profile information.
class Teacher {
  const Teacher({
    required this.id,
    required this.name,
    required this.email,
    required this.department,
    this.designation = 'Lecturer',
    this.phone = '',
  });

  final String id;
  final String name;
  final String email;
  final String department;
  final String designation;
  final String phone;

  Teacher copyWith({
    String? name,
    String? email,
    String? department,
    String? designation,
    String? phone,
  }) {
    return Teacher(
      id: id,
      name: name ?? this.name,
      email: email ?? this.email,
      department: department ?? this.department,
      designation: designation ?? this.designation,
      phone: phone ?? this.phone,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'department': department,
    'designation': designation,
    'phone': phone,
  };

  factory Teacher.fromMap(Map<String, dynamic> map) => Teacher(
    id: map['id'] as String,
    name: map['name'] as String,
    email: map['email'] as String,
    department: map['department'] as String,
    designation: map['designation'] as String? ?? 'Lecturer',
    phone: map['phone'] as String? ?? '',
  );
}
