import 'package:flutter/material.dart';

import 'package:train_tracking/src/train/sample_train.dart';
import 'package:train_tracking/src/ui/screens/live_map_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final trains = SampleTrain.all.where((train) {
      final haystack = '${train.number} ${train.name} ${train.origin} ${train.destination}'.toLowerCase();
      return haystack.contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F5),
      appBar: AppBar(
        title: const Text('RailSaathi'),
        backgroundColor: const Color(0xFFF5F7F5),
        actions: [
          IconButton(
            tooltip: 'Saved trips',
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Saved trips are coming in the next build batch.')),
            ),
            icon: const Icon(Icons.bookmark_border_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text('Find a train', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Search sample services by train or station.', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Train name, number or station',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(onPressed: () { _search.clear(); setState(() {}); }, icon: const Icon(Icons.close)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFFF2D8), borderRadius: BorderRadius.circular(12)),
            child: const Row(children: [
              Icon(Icons.info_outline_rounded, size: 18),
              SizedBox(width: 8),
              Expanded(child: Text('Demo only — train names, timings and running status are fictional sample data.')),
            ]),
          ),
          const SizedBox(height: 18),
          for (final train in trains) _TrainCard(train: train),
          if (trains.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: Text('No sample trains match that search.')),
            ),
        ],
      ),
    );
  }
}

class _TrainCard extends StatelessWidget {
  final SampleTrain train;
  const _TrainCard({required this.train});

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(train.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
          Text(train.number, style: const TextStyle(color: Color(0xFF526157))),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _StationTime(station: train.origin, time: train.departure)),
          const Icon(Icons.arrow_forward_rounded, color: Color(0xFF14773A)),
          Expanded(child: _StationTime(station: train.destination, time: train.arrival, alignEnd: true)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.circle, size: 9, color: Color(0xFF14773A)),
          const SizedBox(width: 7),
          Expanded(child: Text(train.status, style: const TextStyle(color: Color(0xFF526157)))),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LiveMapScreen())),
            child: const Text('View demo'),
          ),
        ]),
      ]),
    ),
  );
}

class _StationTime extends StatelessWidget {
  final String station;
  final String time;
  final bool alignEnd;
  const _StationTime({required this.station, required this.time, this.alignEnd = false});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(time, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      Text(station, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF526157))),
    ],
  );
}
