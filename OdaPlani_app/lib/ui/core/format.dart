import 'package:intl/intl.dart';

final _num = NumberFormat('0.00', 'tr');
final _date = DateFormat('d MMM y', 'tr');

String meters(double v) => '${_num.format(v)} m';
String squareMeters(double v) => '${_num.format(v)} m²';
String shortDate(DateTime d) => _date.format(d);
