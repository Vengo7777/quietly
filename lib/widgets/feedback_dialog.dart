import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

Future<void> showFeedback(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const FeedbackDialog());

class FeedbackDialog extends StatefulWidget {
  const FeedbackDialog({super.key});
  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  final message = TextEditingController();
  int rating = 4;
  String category = 'voice';
  bool sending = false, sent = false;
  String? error;
  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (message.text.trim().length < 3) {
      setState(() => error = 'Напишите хотя бы несколько слов.');
      return;
    }
    setState(() {
      sending = true;
      error = null;
    });
    final client = http.Client();
    try {
      const server = String.fromEnvironment('VOICE_SERVER_URL');
      final base = server.isNotEmpty
          ? server
          : kIsWeb
          ? Uri.base.origin
          : 'http://127.0.0.1:8877';
      final response = await client
          .post(
            Uri.parse(base).resolve('/api/feedback'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'rating': rating,
              'category': category,
              'message': message.text.trim(),
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 201) throw StateError('feedback');
      if (mounted) setState(() => sent = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Не удалось сохранить отзыв. Проверьте подключение к просмотру и попробуйте ещё раз.',
        );
      }
    } finally {
      client.close();
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(sent ? 'Спасибо за отзыв' : 'Как прошла прогулка?'),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: sent
            ? const Text(
                'Отзыв сохранён на локальном сервере. Его можно учесть при следующем обновлении приложения.',
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Оцените удобство приложения'),
                  Wrap(
                    children: List.generate(
                      5,
                      (i) => IconButton(
                        tooltip: 'Оценка ${i + 1}',
                        onPressed: () => setState(() => rating = i + 1),
                        icon: Icon(
                          i < rating
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: const Color(0xFF707C36),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children:
                        {
                              'voice': 'Голос',
                              'map': 'Карта',
                              'route': 'Маршрут',
                              'places': 'Места',
                              'other': 'Другое',
                            }.entries
                            .map(
                              (e) => ChoiceChip(
                                label: Text(e.value),
                                selected: category == e.key,
                                onSelected: (_) =>
                                    setState(() => category = e.key),
                              ),
                            )
                            .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: message,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: 'Что улучшить?',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Отправляется только этот текст, оценка и тема. Геопозиция не добавляется. Не указывайте личные данные. Отзыв останется на локальном сервере.',
                    style: TextStyle(fontSize: 12, height: 1.5),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: sending ? null : () => Navigator.pop(context),
        child: Text(sent ? 'Закрыть' : 'Отмена'),
      ),
      if (!sent)
        FilledButton(
          onPressed: sending ? null : submit,
          child: Text(sending ? 'Сохраняем…' : 'Отправить отзыв'),
        ),
    ],
  );
}
