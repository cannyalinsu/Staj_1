import 'package:intl/intl.dart';

final _num = NumberFormat('0.00', 'tr');

String meters(double v) => '${_num.format(v)} m';
String squareMeters(double v) => '${_num.format(v)} m²';
