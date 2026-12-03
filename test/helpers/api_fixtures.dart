import 'dart:convert';
import 'dart:io';

/// The decoded `data` of a platform example response in `test/fixtures/api/` (see the README there).
///
/// Each call decodes the file again, so a test may change what it gets.
Object? apiData(String name) =>
    (jsonDecode(File('test/fixtures/api/$name.json').readAsStringSync()) as Map<String, dynamic>)['data'];

/// [apiData] for a response whose `data` is an object.
Map<String, dynamic> apiObject(String name) => apiData(name)! as Map<String, dynamic>;
