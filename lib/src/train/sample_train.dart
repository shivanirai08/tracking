/// Clearly synthetic train cards for the resume demo; not official schedule data.
class SampleTrain {
  final String number;
  final String name;
  final String origin;
  final String destination;
  final String departure;
  final String arrival;
  final String status;

  const SampleTrain({
    required this.number,
    required this.name,
    required this.origin,
    required this.destination,
    required this.departure,
    required this.arrival,
    required this.status,
  });

  static const all = [
    SampleTrain(
      number: 'RS 12001',
      name: 'Yamuna Express Demo',
      origin: 'New Delhi',
      destination: 'Agra Cantt',
      departure: '08:10',
      arrival: '11:35',
      status: 'On time · sample',
    ),
    SampleTrain(
      number: 'RS 12002',
      name: 'Taj Corridor Demo',
      origin: 'New Delhi',
      destination: 'Agra Cantt',
      departure: '12:40',
      arrival: '16:05',
      status: '12 min late · sample',
    ),
    SampleTrain(
      number: 'RS 12003',
      name: 'Braj Intercity Demo',
      origin: 'Mathura Junction',
      destination: 'Agra Cantt',
      departure: '17:20',
      arrival: '18:35',
      status: 'On time · sample',
    ),
  ];
}
