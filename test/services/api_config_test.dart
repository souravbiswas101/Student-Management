import 'package:flutter_test/flutter_test.dart';
import 'package:student_management_app/core/constants/api_config.dart';

void main() {
  test('normalize turns a typed IP into a full API address', () {
    expect(ApiConfig.normalize('192.168.0.5'), 'http://192.168.0.5:3000/api');
    expect(
      ApiConfig.normalize(' 192.168.0.5:4000 '),
      'http://192.168.0.5:4000/api',
    );
    expect(
      ApiConfig.normalize('http://10.0.0.2:3000/api/'),
      'http://10.0.0.2:3000/api',
    );
    expect(
      ApiConfig.normalize('https://edutrack.example.com'),
      'https://edutrack.example.com/api',
    );
  });

  test('a server address without /api still reaches the API', () {
    for (final url in [
      'https://student-management-sg9w.onrender.com',
      'https://student-management-sg9w.onrender.com/',
      'https://student-management-sg9w.onrender.com/api',
      'https://student-management-sg9w.onrender.com/api/',
    ]) {
      expect(
        ApiConfig.normalize(url),
        'https://student-management-sg9w.onrender.com/api',
      );
    }
  });
}
