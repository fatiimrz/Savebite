import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'category_service.dart';

// Modified by Fatima Raza  — added image compression,
// HTTP timeout, and faster retry delays to speed up AI analysis.
class AiListingService {
  static const String _apiKey =
      'AQ.Ab8RN6KO4Ji-YJkEqw3QacdohlXlwhyjSGcqmze5p5BIdKki4w';

  // Primary + fallback models (2.0 and 1.5 are deprecated)
  static const String _primaryModel = 'gemini-3.8-flash';
  static const String _fallbackModel = 'gemini-3.5-flash-lite';

  static String _apiUrl(String model) =>
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$_apiKey';

  // Resize image to max 800px on longest side to reduce payload.
  // A 4MB phone photo becomes ~80-150KB — massive speedup.
  static Future<Uint8List> _compressImage(Uint8List imageBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        imageBytes,
        targetWidth: 800,
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData != null) {
        return byteData.buffer.asUint8List();
      }
    } catch (e) {
      debugPrint('Image compression failed, using original: \$e');
    }
    return imageBytes;
  }

  static Future<Map<String, dynamic>?> analyzeFood(
    Uint8List imageBytes, {
    String fileName = 'image.jpg',
  }) async {
    try {
      // Compress image to reduce upload size and speed up API call
      final compressed = await _compressImage(imageBytes);
      debugPrint(
        'AI: Original \${imageBytes.length} bytes -> Compressed \${compressed.length} bytes',
      );
      final base64Image = base64Encode(compressed);
      const mediaType = 'image/png'; // dart:ui outputs PNG

      final prompt =
          '''Analyze this food item image. Return ONLY a JSON object with ALL these fields, no other text:
{
  "title": "A short appealing name (2-5 words)",
  "description": "Brief appetizing description (1-2 sentences)",
  "ingredients": "Comma-separated list of likely ingredients",
  "allergens": "Comma-separated allergens (gluten, dairy, nuts, eggs, soy, shellfish, sesame) or None detected",
  "category": "One of: ${CategoryService.categories.join(', ')}",
  "originalPrice": "Estimated original retail price in USD as a number (e.g. 12.99)",
  "salePrice": "Suggested discounted price (30-50% off original) as a number (e.g. 6.99)",
  "quantity": "Estimated number of servings or items visible (as a number, e.g. 4)",
  "pickupBy": "Suggested pickup deadline (e.g. 7:00 PM, 9:00 PM, etc.)",
  "dietaryTags": ["list", "of", "applicable", "tags"]
}

For dietaryTags, include any that apply from: Vegetarian, Vegan, Gluten-Free, Dairy-Free, Nut-Free, Halal, Kosher.
Be specific and accurate. Return ONLY the JSON, no markdown backticks, no explanation.''';

      final body = jsonEncode({
        'contents': [
          {
            'parts': [
              {
                'inlineData': {'mimeType': mediaType, 'data': base64Image},
              },
              {'text': prompt},
            ],
          },
        ],
        'generationConfig': {'temperature': 0.2, 'maxOutputTokens': 512},
      });

      // Try primary model, then fallback, with retries on 503/429
      for (final model in [_primaryModel, _fallbackModel]) {
        for (int attempt = 1; attempt <= 2; attempt++) {
          try {
            final response = await http
                .post(
                  Uri.parse(_apiUrl(model)),
                  headers: {'Content-Type': 'application/json'},
                  body: body,
                )
                .timeout(const Duration(seconds: 30));

            if (response.statusCode == 200) {
              final data = jsonDecode(response.body);
              final candidates = data['candidates'] as List;
              if (candidates.isEmpty) continue;
              String text =
                  (candidates[0]['content']['parts'][0]['text'] as String)
                      .trim();
              if (text.startsWith('```json')) text = text.substring(7);
              if (text.startsWith('```')) text = text.substring(3);
              if (text.endsWith('```'))
                text = text.substring(0, text.length - 3);
              return jsonDecode(text.trim()) as Map<String, dynamic>;
            } else if (response.statusCode == 503 ||
                response.statusCode == 429) {
              debugPrint(
                'Model $model attempt $attempt: ${response.statusCode} — retrying...',
              );
              await Future.delayed(Duration(seconds: attempt));
              continue;
            } else {
              debugPrint(
                'Gemini API error ($model): ${response.statusCode} — ${response.body}',
              );
              break; // Non-retryable error, try next model
            }
          } catch (e) {
            print('Network error ($model attempt $attempt): $e');
            if (attempt < 2) {
              await Future.delayed(Duration(seconds: attempt));
            }
          }
        }
      }

      debugPrint('All AI models failed after retries');
      return null;
    } catch (e) {
      debugPrint('AI analysis error: $e');
      return null;
    }
  }
}
