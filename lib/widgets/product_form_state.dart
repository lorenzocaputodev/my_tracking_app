import 'package:flutter/widgets.dart';

import '../models/pack_config.dart';
import '../models/tracked_product.dart';
import '../utils/app_formatters.dart';
import '../utils/minutes_presets.dart';

// --- Stato del form prodotto ---

class ProductFormState {
  final name = TextEditingController();
  final packCost = TextEditingController();
  final pieces = TextEditingController();
  final directCost = TextEditingController();
  final minutes = TextEditingController(text: '0');

  int dailyGoal = 10;
  bool tracksInventory = true;
  int? selectedPresetMinutes = 0;
  bool minutesCustomMode = false;

  ({String text, double value})? _loadedPackCost;
  ({String text, double value})? _loadedDirectCost;

  static double? _decimal(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  static double? _keepIfUntouched(
    TextEditingController field,
    ({String text, double value})? loaded,
  ) {
    if (loaded != null && field.text.trim() == loaded.text) {
      return loaded.value;
    }
    return _decimal(field.text);
  }

  void load(TrackedProduct product) {
    name.text = product.name;
    packCost.text = formatDecimal(product.totalCost);
    _loadedPackCost = (text: packCost.text, value: product.totalCost);
    pieces.text = '${product.pieces}';
    final directUnitCost = product.directUnitCost;
    directCost.text =
        directUnitCost == null ? '' : formatDecimal(directUnitCost);
    _loadedDirectCost = directUnitCost == null
        ? null
        : (text: directCost.text, value: directUnitCost);
    minutes.text = '${product.minutesLost}';
    dailyGoal = product.dailyLimit;
    tracksInventory = product.tracksInventory;
    selectedPresetMinutes = presetForMinutes(product.minutesLost)?.minutes;
    minutesCustomMode = selectedPresetMinutes == null;
  }

  String get snapshot => [
        name.text.trim(),
        packCost.text.trim(),
        pieces.text.trim(),
        directCost.text.trim(),
        minutes.text.trim(),
        dailyGoal,
        tracksInventory,
      ].join('|');

  bool get isValid {
    final minutesValue = int.tryParse(minutes.text.trim());
    if (name.text.trim().isEmpty || minutesValue == null || minutesValue < 0) {
      return false;
    }
    if (tracksInventory) {
      final cost = _decimal(packCost.text);
      final count = int.tryParse(pieces.text.trim());
      return cost != null && cost > 0 && count != null && count > 0;
    }
    if (directCost.text.trim().isEmpty) return true;
    final parsed = _decimal(directCost.text);
    return parsed != null && parsed >= 0;
  }

  void selectMinutesPreset(int value) {
    if (value == customMinutesPresetValue) {
      minutesCustomMode = true;
      selectedPresetMinutes = null;
      if (presetForMinutes(int.tryParse(minutes.text.trim()) ?? -999) !=
          null) {
        minutes.clear();
      }
    } else {
      minutesCustomMode = false;
      selectedPresetMinutes = value;
      minutes.text = '$value';
    }
  }

  PackConfig toConfig() => PackConfig(
        name: name.text.trim(),
        totalCost: _keepIfUntouched(packCost, _loadedPackCost) ?? 0,
        pieces: int.tryParse(pieces.text.trim()) ?? 20,
        minutesLost: int.parse(minutes.text.trim()),
        dailyLimit: dailyGoal,
        tracksInventory: tracksInventory,
        directUnitCost: directCost.text.trim().isEmpty
            ? null
            : _keepIfUntouched(directCost, _loadedDirectCost),
      );

  TrackedProduct toNewProduct() {
    final config = toConfig();
    return TrackedProduct.createNew(
      name: config.name,
      totalCost: config.totalCost,
      pieces: config.pieces,
      minutesLost: config.minutesLost,
      dailyLimit: config.dailyLimit,
      tracksInventory: config.tracksInventory,
      directUnitCost: config.directUnitCost,
    );
  }

  void dispose() {
    name.dispose();
    packCost.dispose();
    pieces.dispose();
    directCost.dispose();
    minutes.dispose();
  }
}
