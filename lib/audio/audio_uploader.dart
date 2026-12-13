import 'dart:io';
import 'package:dio/dio.dart';

class AudioUploader {
  Future<FormData> buildFormData(String filePath) async {
    final file = File(filePath);
    return FormData.fromMap({
      'audio': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split('/').last,
      ),
    });
  }
}

