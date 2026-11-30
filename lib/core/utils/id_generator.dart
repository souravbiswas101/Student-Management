/// Generates unique IDs like `tch-1732100000000000-3`.
class IdGenerator {
  IdGenerator._();

  static int _counter = 0;

  static String next(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${_counter++}';
}
