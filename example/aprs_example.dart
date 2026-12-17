import 'package:aprs/aprs.dart';

void main() {
  final packet = decodeTnc2('M0LTE-9>APZ001,WIDE1-1,qAR,M0LTE-10:=5127.00N/00058.80W>088/036Mobile');
  if (packet.data is PositionReport) {
    final report = packet.data as PositionReport;
    print('${report.courseDegrees} deg at ${report.speedKnots} kn');
  }

  final beacon = Aprs.from('M0LTE-9')
      .via(['WIDE1-1', 'WIDE2-1'])
      .position(51.4543, -0.9781)
      .symbol(Symbols.car)
      .courseDegrees(88)
      .speedKnots(36)
      .altitudeFeet(120)
      .comment('Mobile')
      .build();
  print(beacon.toTnc2());
}
