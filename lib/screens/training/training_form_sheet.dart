import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/training_item.dart';
import '../../providers/training_provider.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/dialogs.dart';

/// Tekrarlayan hata ekleme / düzenleme formu (alt sayfa olarak açılır).
class TrainingFormSheet extends ConsumerStatefulWidget {
  const TrainingFormSheet({super.key, this.item});
  final TrainingItem? item;

  @override
  ConsumerState<TrainingFormSheet> createState() => _TrainingFormSheetState();
}

class _TrainingFormSheetState extends ConsumerState<TrainingFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _exercise;
  late TrainingCategory _category;
  late int _occurrences;
  bool _saving = false;

  bool get _isEdit => widget.item != null;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    _title = TextEditingController(text: i?.title ?? '');
    _description = TextEditingController(text: i?.description ?? '');
    _category = i?.category ?? TrainingCategory.crosshairPlacement;
    _exercise = TextEditingController(text: i?.exercise ?? _category.suggestions.first);
    _occurrences = i?.occurrences ?? 1;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _exercise.dispose();
    super.dispose();
  }

  /// Kategori değişince, egzersiz alanı boşsa ya da önceki kategorinin
  /// önerilerinden biriyse yeni kategorinin ilk önerisini yaz.
  void _changeCategory(TrainingCategory c) {
    final current = _exercise.text.trim();
    final wasSuggestion = current.isEmpty || _category.suggestions.contains(current);
    setState(() => _category = c);
    if (wasSuggestion) _exercise.text = c.suggestions.first;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final base = widget.item;
    final item = base == null
        ? TrainingItem(
            title: _title.text.trim(),
            description: _description.text.trim(),
            category: _category,
            occurrences: _occurrences,
            exercise: _exercise.text.trim(),
            createdAt: DateTime.now(),
          )
        : base.copyWith(
            title: _title.text.trim(),
            description: _description.text.trim(),
            category: _category,
            occurrences: _occurrences,
            exercise: _exercise.text.trim(),
          );

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(trainingProvider.notifier).save(item);
      navigator.pop();
      showMessengerSnack(messenger, _isEdit ? 'Güncellendi' : 'Çalışma planına eklendi');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessengerSnack(messenger, 'Kaydedilemedi: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Klavye açıldığında form yukarı kaysın.
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Form(
        key: _formKey,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(_isEdit ? 'Hatayı Düzenle' : 'Tekrarlayan Hata Ekle', style: AppText.display(22)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Hata',
                hintText: 'ör. Köşelerde nişan yerde kalıyor',
              ),
              validator: (v) => Validators.textLength(v, field: 'Hata', min: 3, max: 80),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TrainingCategory>(
              initialValue: _category,
              dropdownColor: AppColors.cardHigh,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: [
                for (final c in TrainingCategory.values)
                  DropdownMenuItem(value: c, child: Text(c.label)),
              ],
              onChanged: (c) {
                if (c != null) _changeCategory(c);
              },
            ),
            const SizedBox(height: 12),
            // Tekrar sayısı sayacı
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.cardHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Expanded(child: Text('Kaç kez tekrarlandı?')),
                  IconButton(
                    onPressed: _occurrences > 1 ? () => setState(() => _occurrences--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  SizedBox(
                    width: 32,
                    child: Text(
                      '$_occurrences',
                      textAlign: TextAlign.center,
                      style: AppText.display(22, color: AppColors.accent),
                    ),
                  ),
                  IconButton(
                    onPressed: _occurrences < 99 ? () => setState(() => _occurrences++) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _description,
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(
                labelText: 'Açıklama (opsiyonel)',
                hintText: 'Hangi durumlarda oluyor?',
                alignLabelWithHint: true,
              ),
              validator: (v) => Validators.textLength(v, field: 'Açıklama', max: 300),
            ),
            const SizedBox(height: 16),
            const Text('Önerilen egzersizler', style: AppText.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in _category.suggestions)
                  ActionChip(
                    label: Text(s, style: const TextStyle(fontSize: 12)),
                    backgroundColor: AppColors.cardHigh,
                    side: BorderSide(
                      color: _exercise.text == s ? AppColors.accent : AppColors.border,
                    ),
                    onPressed: () => setState(() => _exercise.text = s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _exercise,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Egzersiz',
                prefixIcon: Icon(Icons.fitness_center),
              ),
              validator: (v) => Validators.textLength(v, field: 'Egzersiz', min: 3, max: 200),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_isEdit ? 'Güncelle' : 'Plana Ekle'),
            ),
          ],
        ),
      ),
    );
  }
}
