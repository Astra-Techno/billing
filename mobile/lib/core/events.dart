import 'package:flutter/foundation.dart';

/// Bumped whenever a bill or payment is saved, so lists can reload.
final billsChanged = ValueNotifier<int>(0);

void notifyBillsChanged() => billsChanged.value++;

/// Asks the Bills tab to show one filter, e.g. 'overdue', when opened from Home.
final billsFilterRequest = ValueNotifier<String?>(null);
