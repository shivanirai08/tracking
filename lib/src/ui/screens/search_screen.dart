import 'package:flutter/material.dart';

import 'package:train_tracking/src/tracking/saved_trips_store.dart';
import 'package:train_tracking/src/train/sample_train.dart';
import 'package:train_tracking/src/ui/app_copy.dart';
import 'package:train_tracking/src/ui/screens/live_map_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _search = TextEditingController();
  final _savedTrips = SavedTripsStore();
  Set<String> _savedNumbers = <String>{};
  bool _hindi = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
    _loadLanguage();
  }

  Future<void> _loadSaved() async {
    final saved = await _savedTrips.load();
    if (mounted) setState(() => _savedNumbers = saved);
  }

  Future<void> _loadLanguage() async {
    final hindi = await _savedTrips.loadHindi();
    if (mounted) setState(() => _hindi = hindi);
  }

  Future<void> _toggleLanguage() async {
    final next = !_hindi;
    setState(() => _hindi = next);
    await _savedTrips.saveHindi(next);
  }

  Future<void> _toggleSaved(SampleTrain train) async {
    final updated = {..._savedNumbers};
    if (!updated.add(train.number)) updated.remove(train.number);
    await _savedTrips.save(updated);
    if (mounted) setState(() => _savedNumbers = updated);
  }

  Future<void> _showSavedTrips() async {
    final copy = AppCopy(_hindi);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(builder: (context, updateSheet) {
        final saved = SampleTrain.all.where((train) => _savedNumbers.contains(train.number)).toList();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(copy.savedTrips, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (saved.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(copy.emptySaved)),
              for (final train in saved)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(train.name),
                  subtitle: Text('${copy.station(train.origin)} → ${copy.station(train.destination)} · ${train.number}'),
                  trailing: IconButton(
                    tooltip: copy.removeSaved,
                    icon: const Icon(Icons.bookmark_remove_outlined),
                    onPressed: () async {
                      await _toggleSaved(train);
                      updateSheet(() {});
                    },
                  ),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LiveMapScreen(train: train, hindi: _hindi))),
                ),
            ]),
          ),
        );
      }),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = AppCopy(_hindi);
    final query = _search.text.trim().toLowerCase();
    final trains = SampleTrain.all.where((train) {
      final haystack = '${train.number} ${train.name} ${train.origin} ${train.destination} ${train.via.join(' ')}'.toLowerCase();
      return haystack.contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F5),
      appBar: AppBar(
        title: Text(copy.appName),
        backgroundColor: const Color(0xFFF5F7F5),
        actions: [
          TextButton(onPressed: _toggleLanguage, child: Text(_hindi ? 'EN' : 'हिंदी')),
          IconButton(
            tooltip: 'Saved trips',
            onPressed: _showSavedTrips,
            icon: Icon(_savedNumbers.isEmpty ? Icons.bookmark_border_rounded : Icons.bookmark_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(copy.findTrain, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(copy.searchSubtitle, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: copy.searchHint,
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
            child: Row(children: [
              Icon(Icons.info_outline_rounded, size: 18),
              SizedBox(width: 8),
              Expanded(child: Text(copy.disclaimer)),
            ]),
          ),
          const SizedBox(height: 18),
          for (final train in trains)
            _TrainCard(
              train: train,
              isSaved: _savedNumbers.contains(train.number),
              onToggleSaved: () => _toggleSaved(train),
              hindi: _hindi,
            ),
          if (trains.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: Text(copy.noResults)),
            ),
        ],
      ),
    );
  }
}

class _TrainCard extends StatelessWidget {
  final SampleTrain train;
  final bool isSaved;
  final VoidCallback onToggleSaved;
  final bool hindi;
  const _TrainCard({required this.train, required this.isSaved, required this.onToggleSaved, required this.hindi});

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
          Expanded(child: _StationTime(station: AppCopy(hindi).station(train.origin), time: train.departure)),
          const Icon(Icons.arrow_forward_rounded, color: Color(0xFF14773A)),
          Expanded(child: _StationTime(station: AppCopy(hindi).station(train.destination), time: train.arrival, alignEnd: true)),
        ]),
        if (train.via.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            '${hindi ? 'मार्ग:' : 'Via:'} ${train.via.map(AppCopy(hindi).station).join(' · ')}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF526157)),
          ),
        ],
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.circle, size: 9, color: Color(0xFF14773A)),
          const SizedBox(width: 7),
          Expanded(child: Text(train.number == 'RS 12002' ? AppCopy(hindi).lateSample : AppCopy(hindi).onTimeSample, style: const TextStyle(color: Color(0xFF526157)))),
          IconButton(
            tooltip: isSaved ? AppCopy(hindi).removeSaved : AppCopy(hindi).saveTrip,
            visualDensity: VisualDensity.compact,
            onPressed: onToggleSaved,
            icon: Icon(isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LiveMapScreen(train: train, hindi: hindi))),
            child: Text(AppCopy(hindi).viewDemo),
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
