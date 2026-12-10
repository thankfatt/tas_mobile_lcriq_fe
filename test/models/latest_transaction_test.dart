import 'package:flutter_test/flutter_test.dart';
import 'package:lcr_demo/models.dart';

void main() {
  test('parses latest transaction fields without losing zero values', () {
    final transaction = LatestTransaction.fromJson({
      'sale_number': 417,
      'product_number': 0,
      'start_time': '10/12/26 17:16:55',
      'finish_time': '10/12/26 17:17:09',
      'gross_quantity': '0',
      'net_quantity': '0',
    });

    expect(transaction.saleNumber, '417');
    expect(transaction.productNumber, '0');
    expect(transaction.startTime, '10/12/26 17:16:55');
    expect(transaction.finishTime, '10/12/26 17:17:09');
    expect(transaction.grossQuantity, '0');
    expect(transaction.netQuantity, '0');
  });

  test('keeps absent transaction values null', () {
    final transaction = LatestTransaction.fromJson({
      'sale_number': null,
      'product_number': null,
      'start_time': null,
      'finish_time': null,
      'gross_quantity': null,
      'net_quantity': null,
    });

    expect(transaction.saleNumber, isNull);
    expect(transaction.grossQuantity, isNull);
    expect(transaction.netQuantity, isNull);
  });
}
