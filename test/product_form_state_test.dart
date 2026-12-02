import 'package:flutter_test/flutter_test.dart';

import 'package:my_tracking_app/models/tracked_product.dart';
import 'package:my_tracking_app/widgets/product_form_state.dart';

void main() {
  test('i costi non toccati restano esatti al salvataggio', () {
    final form = ProductFormState()
      ..load(
        const TrackedProduct(
          id: 'p1',
          name: 'Svapo',
          totalCost: 5.555,
          pieces: 3,
          tracksInventory: false,
          directUnitCost: 0.125,
        ),
      );
    form.name.text = 'Svapo nuovo';

    final config = form.toConfig();

    expect(config.name, 'Svapo nuovo');
    expect(config.totalCost, 5.555);
    expect(config.directUnitCost, 0.125);
    form.dispose();
  });

  test('un costo modificato usa il nuovo valore', () {
    final form = ProductFormState()
      ..load(
        const TrackedProduct(
          id: 'p1',
          name: 'Svapo',
          totalCost: 5.555,
          pieces: 3,
          tracksInventory: false,
          directUnitCost: 0.125,
        ),
      );
    form.packCost.text = '6,5';
    form.directCost.text = '0,2';

    final config = form.toConfig();

    expect(config.totalCost, 6.5);
    expect(config.directUnitCost, 0.2);
    form.dispose();
  });
}
