import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/ui.dart';

// Location de véhicules : catalogue, réservation, mes locations.

const _jours = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
const _mois = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];

String _date(DateTime d) =>
    '${_jours[d.weekday - 1]} ${d.day} ${_mois[d.month - 1]}, ${d.hour.toString().padLeft(2, '0')}h${d.minute.toString().padLeft(2, '0')}';

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}:00';

/// Statut de location → couleurs des pastilles de course.
String _pill(String? s) => switch (s) {
      'pending' => 'requested',
      'confirmed' => 'accepted',
      'ongoing' => 'in_progress',
      'rejected' => 'cancelled',
      _ => s ?? '',
    };

Future<DateTime?> _pickDateTime(BuildContext context, DateTime initial, {DateTime? first}) async {
  final d = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: first ?? DateTime.now(),
    lastDate: DateTime.now().add(const Duration(days: 365)),
    locale: const Locale('fr'),
  );
  if (d == null || !context.mounted) return null;
  final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (t == null) return null;
  return DateTime(d.year, d.month, d.day, t.hour, t.minute);
}

class _DatesBar extends StatelessWidget {
  const _DatesBar({required this.start, required this.end, required this.onChanged});
  final DateTime start;
  final DateTime end;
  final void Function(DateTime start, DateTime end) onChanged;

  @override
  Widget build(BuildContext context) {
    Widget box(String label, DateTime value, VoidCallback onTap) => Expanded(
          child: Material(
            color: Y.brume,
            borderRadius: BorderRadius.circular(Y.rCtrl),
            child: InkWell(
              borderRadius: BorderRadius.circular(Y.rCtrl),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(color: Y.ardoise, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text(_date(value), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        );
    return Row(children: [
      box('Début', start, () async {
        final d = await _pickDateTime(context, start);
        if (d != null) onChanged(d, end.isAfter(d) ? end : d.add(const Duration(days: 1)));
      }),
      const SizedBox(width: 10),
      box('Retour', end, () async {
        final d = await _pickDateTime(context, end, first: start);
        if (d != null && d.isAfter(start)) onChanged(start, d);
      }),
    ]);
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.url, this.height = 170});
  final String? url;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: url == null
            ? Container(
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFE4E9F0), Color(0xFFF4F6F9)])),
                child: const Icon(Icons.directions_car_filled_outlined, size: 64, color: Y.nuit3),
              )
            : Image.network(url!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: Y.brume)),
      );
}

// ---------------------------------------------------------------- Catalogue

class RentalCatalogScreen extends StatefulWidget {
  const RentalCatalogScreen({super.key});

  @override
  State<RentalCatalogScreen> createState() => _RentalCatalogScreenState();
}

class _RentalCatalogScreenState extends State<RentalCatalogScreen> {
  late DateTime _start;
  late DateTime _end;
  String _driver = '';
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now().add(const Duration(days: 1));
    _start = DateTime(t.year, t.month, t.day, 9);
    _end = _start.add(const Duration(days: 1));
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await context.read<Session>().api.get('/rentals/vehicles', query: {
        'starts_at': _iso(_start),
        'ends_at': _iso(_end),
        if (_driver.isNotEmpty) 'chauffeur': _driver,
      });
      if (mounted) setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = (_data?['vehicles'] as List?) ?? [];
    final days = _data?['days'] ?? 1;
    final open = _data?['open'] ?? 0;
    return Scaffold(
      backgroundColor: Y.brume,
      appBar: AppBar(title: const Text('Louer un véhicule'), actions: [
        TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyRentalsScreen())).then((_) => _load()),
          child: Text(open > 0 ? 'Mes locations ($open)' : 'Mes locations'),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _DatesBar(start: _start, end: _end, onChanged: (s, e) {
            setState(() {
              _start = s;
              _end = e;
            });
            _load();
          }),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '', label: Text('Tous')),
              ButtonSegment(value: '1', label: Text('Avec chauffeur')),
              ButtonSegment(value: '0', label: Text('Je conduis')),
            ],
            selected: {_driver},
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(selectedBackgroundColor: Y.nuit, selectedForegroundColor: Colors.white, side: const BorderSide(color: Y.trait)),
            onSelectionChanged: (s) {
              setState(() => _driver = s.first);
              _load();
            },
          ),
          const SizedBox(height: 12),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: const TextStyle(color: Y.alerte)))
          else if (_data == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (vehicles.isEmpty)
            const EmptyState(icon: Icons.key_outlined, title: 'Aucun véhicule', message: 'Essayez sans le filtre chauffeur.')
          else
            for (final v in vehicles.cast<Map>()) ...[
              _VehicleCard(
                v: Map<String, dynamic>.from(v),
                days: days,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => RentalVehicleScreen(vehicle: Map<String, dynamic>.from(v), start: _start, end: _end)),
                ).then((_) => _load()),
              ),
              const SizedBox(height: 12),
            ],
        ]),
      ),
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.v, required this.days, required this.onTap});
  final Map<String, dynamic> v;
  final dynamic days;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final available = v['available'] == true;
    final photos = (v['photos'] as List?) ?? [];
    return Opacity(
      opacity: available ? 1 : .65,
      child: Panel(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            _Photo(url: photos.isEmpty ? null : photos.first.toString()),
            Positioned(left: 10, top: 10, child: _Tag(v['category_label'].toString())),
            if (!available) const Positioned(right: 10, top: 10, child: _Tag('Déjà réservé à ces dates', danger: true)),
          ]),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v['name'].toString(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text((v['specs'] as List).join(' · '), style: const TextStyle(color: Y.ardoise)),
              Text(v['driver_mode_label'].toString(), style: const TextStyle(color: Y.ardoise)),
              const SizedBox(height: 8),
              Text.rich(TextSpan(children: [
                TextSpan(text: v['daily_rate_label'].toString(), style: const TextStyle(fontFamily: Y.display, fontSize: 18)),
                const TextSpan(text: ' / jour', style: TextStyle(color: Y.ardoise)),
              ])),
              if ((days as num) > 1)
                Text('$days jours : ${money(v['estimate'] as num)}', style: const TextStyle(color: Y.ardoise)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.danger = false});
  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: danger ? const Color(0xFFFDE8EB) : Colors.white, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: danger ? const Color(0xFFA50E26) : Y.nuit)),
      );
}

// ---------------------------------------------------------------- Fiche et réservation

class RentalVehicleScreen extends StatefulWidget {
  const RentalVehicleScreen({super.key, required this.vehicle, required this.start, required this.end});
  final Map<String, dynamic> vehicle;
  final DateTime start;
  final DateTime end;

  @override
  State<RentalVehicleScreen> createState() => _RentalVehicleScreenState();
}

class _RentalVehicleScreenState extends State<RentalVehicleScreen> {
  late DateTime _start = widget.start;
  late DateTime _end = widget.end;
  late bool _driver = widget.vehicle['driver_mode'] == 'required';
  bool _delivery = false;
  String _payment = 'cash';
  bool _accept = false;
  bool _sending = false;
  Map<String, dynamic>? _quote;
  String? _quoteError;
  final _licence = TextEditingController();
  final _address = TextEditingController();
  final _note = TextEditingController();
  Timer? _debounce;

  Map<String, dynamic> get v => widget.vehicle;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _licence.dispose();
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  void _compute() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final r = await context.read<Session>().api.get('/rentals/vehicles/${v['id']}/quote', query: {
          'starts_at': _iso(_start),
          'ends_at': _iso(_end),
          'with_driver': _driver ? 1 : 0,
          'pickup_mode': _delivery ? 'delivery' : 'agency',
        });
        if (mounted) {
          setState(() {
            _quote = Map<String, dynamic>.from(r['quote'] as Map);
            _quoteError = null;
          });
        }
      } on ApiException catch (e) {
        if (mounted) {
          setState(() {
            _quote = null;
            _quoteError = e.message;
          });
        }
      }
    });
  }

  Future<void> _book() async {
    if (!_driver && _licence.text.trim().isEmpty) return toast(context, 'Indiquez votre numéro de permis.', error: true);
    if (_delivery && _address.text.trim().isEmpty) return toast(context, 'Indiquez l\'adresse de livraison.', error: true);
    if (!_accept) return toast(context, 'Acceptez les conditions de location.', error: true);
    setState(() => _sending = true);
    try {
      final r = await context.read<Session>().api.post('/rentals/vehicles/${v['id']}/book', {
        'starts_at': _iso(_start),
        'ends_at': _iso(_end),
        'with_driver': _driver,
        'pickup_mode': _delivery ? 'delivery' : 'agency',
        if (_delivery) 'pickup_address': _address.text.trim(),
        if (!_driver) 'licence_number': _licence.text.trim(),
        'note': _note.text.trim(),
        'payment_method': _payment,
        'accept': 1,
      });
      if (!mounted) return;
      toast(context, r['message']?.toString() ?? 'Réservation envoyée.');
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => RentalDetailScreen(reference: r['rental']['reference'].toString())));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = (v['photos'] as List?) ?? [];
    final q = _quote;
    final wallet = num.tryParse('${context.watch<Session>().user['wallet'] ?? 0}') ?? 0;
    final available = q?['available'] != false;
    return Scaffold(
      backgroundColor: Y.brume,
      appBar: AppBar(title: Text(v['name'].toString())),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        SizedBox(
          height: 220,
          child: photos.isEmpty
              ? const _Photo(url: null, height: 220)
              : PageView(children: [for (final p in photos) _Photo(url: p.toString(), height: 220)]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final s in [...(v['specs'] as List), v['km_label']]) Chip(label: Text(s.toString()), visualDensity: VisualDensity.compact),
            ]),
            if ((v['description'] ?? '').toString().isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 10), child: Text(v['description'].toString(), style: const TextStyle(height: 1.4))),
            const SectionTitle('Réserver'),
            _DatesBar(start: _start, end: _end, onChanged: (s, e) {
              setState(() {
                _start = s;
                _end = e;
              });
              _compute();
            }),
            const SizedBox(height: 12),
            if (v['driver_mode'] == 'optional')
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Je conduis')),
                  ButtonSegment(value: true, label: Text('Avec chauffeur')),
                ],
                selected: {_driver},
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(selectedBackgroundColor: Y.nuit, selectedForegroundColor: Colors.white, side: const BorderSide(color: Y.trait)),
                onSelectionChanged: (s) {
                  setState(() => _driver = s.first);
                  _compute();
                },
              )
            else
              Text(v['driver_mode'] == 'required' ? 'Ce véhicule se loue avec un chauffeur Yawi.' : 'Ce véhicule se loue sans chauffeur.',
                  style: const TextStyle(color: Y.ardoise)),
            if (!_driver) ...[
              const SizedBox(height: 12),
              TextField(controller: _licence, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Numéro de permis de conduire')),
            ],
            const SizedBox(height: 12),
            _Choice(selected: !_delivery, title: 'Prise à l\'agence', subtitle: 'Gratuit', onTap: () {
              setState(() => _delivery = false);
              _compute();
            }),
            _Choice(selected: _delivery, title: 'Livré à mon adresse', subtitle: 'Livraison et reprise', onTap: () {
              setState(() => _delivery = true);
              _compute();
            }),
            if (_delivery) TextField(controller: _address, decoration: const InputDecoration(labelText: 'Adresse de livraison (quartier, repère)')),
            const SizedBox(height: 12),
            TextField(controller: _note, maxLines: 2, decoration: const InputDecoration(labelText: 'Message (facultatif)')),
            const SizedBox(height: 12),
            Panel(
              child: _quoteError != null
                  ? Text(_quoteError!, style: const TextStyle(color: Y.alerte, fontWeight: FontWeight.w600))
                  : q == null
                      ? const Text('Calcul du prix…', style: TextStyle(color: Y.ardoise))
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (final l in (q['lines'] as List))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(children: [Expanded(child: Text(l[0].toString())), Text(l[1].toString())]),
                            ),
                          const Divider(),
                          Row(children: [
                            const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700))),
                            Text(q['total_label'].toString(), style: const TextStyle(fontFamily: Y.display, fontSize: 18)),
                          ]),
                          if (q['deposit_label'] != null)
                            Text('+ caution de ${q['deposit_label']} à la remise, rendue au retour.', style: const TextStyle(color: Y.ardoise, fontSize: 13)),
                          if (!available)
                            const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text('Déjà réservé sur une partie de ces dates.', style: TextStyle(color: Y.alerte, fontWeight: FontWeight.w600)),
                            ),
                        ]),
            ),
            const SectionTitle('Paiement'),
            _Choice(selected: _payment == 'cash', title: 'Espèces à la remise', subtitle: 'Rien à payer maintenant', onTap: () => setState(() => _payment = 'cash')),
            _Choice(selected: _payment == 'wallet', title: 'Portefeuille Yawi', subtitle: 'Solde : ${money(wallet)} · remboursé si refus', onTap: () => setState(() => _payment = 'wallet')),
            CheckboxListTile(
              value: _accept,
              onChanged: (b) => setState(() => _accept = b ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('J\'accepte les conditions de location (annulation gratuite jusqu\'à 24 h avant, carburant, kilométrage, caution).'),
            ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: _sending || q == null || !available ? null : _book,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              child: Text(_sending ? 'Envoi…' : 'Réserver'),
            ),
            const SizedBox(height: 8),
            const Text('Nous confirmons votre réservation au plus vite. Vous êtes prévenu par notification.',
                textAlign: TextAlign.center, style: TextStyle(color: Y.ardoise, fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.selected, required this.title, required this.subtitle, required this.onTap});
  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Panel(
          border: selected ? Y.nuit : Y.trait,
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? Y.nuit : Y.ardoise),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(subtitle, style: const TextStyle(color: Y.ardoise, fontSize: 13)),
              ]),
            ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- Mes locations

class MyRentalsScreen extends StatefulWidget {
  const MyRentalsScreen({super.key});

  @override
  State<MyRentalsScreen> createState() => _MyRentalsScreenState();
}

class _MyRentalsScreenState extends State<MyRentalsScreen> {
  List? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<Session>().api.get('/rentals');
      if (mounted) setState(() => _list = r['rentals'] as List);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Y.brume,
        appBar: AppBar(title: const Text('Mes locations')),
        body: _list == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: _list!.isEmpty
                    ? ListView(children: const [EmptyState(icon: Icons.key_outlined, title: 'Aucune location pour l\'instant')])
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _list!.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final r = Map<String, dynamic>.from(_list![i] as Map);
                          final photos = (r['vehicle']?['photos'] as List?) ?? [];
                          return Panel(
                            padding: EdgeInsets.zero,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RentalDetailScreen(reference: r['reference'].toString())))
                                .then((_) => _load()),
                            child: Row(children: [
                              SizedBox(width: 100, height: 96, child: _Photo(url: photos.isEmpty ? null : photos.first.toString(), height: 96)),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(r['vehicle']?['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                                    Text(_date(DateTime.parse(r['starts_at']).toLocal()), style: const TextStyle(color: Y.ardoise, fontSize: 13)),
                                    const SizedBox(height: 6),
                                    StatusPill(status: _pill(r['status']?.toString()), label: r['status_label'].toString()),
                                  ]),
                                ),
                              ),
                            ]),
                          );
                        },
                      ),
              ),
      );
}

class RentalDetailScreen extends StatefulWidget {
  const RentalDetailScreen({super.key, required this.reference});
  final String reference;

  @override
  State<RentalDetailScreen> createState() => _RentalDetailScreenState();
}

class _RentalDetailScreenState extends State<RentalDetailScreen> {
  Map<String, dynamic>? _r;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await context.read<Session>().api.get('/rentals/${widget.reference}');
      if (mounted) setState(() => _r = Map<String, dynamic>.from(r['rental'] as Map));
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _cancel() async {
    final fee = _r?['cancel_fee_label'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler la location ?'),
        content: Text(fee != null ? 'Des frais de $fee seront retenus (annulation tardive).' : 'L\'annulation est gratuite.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Garder')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Annuler la location')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final r = await context.read<Session>().api.post('/rentals/${widget.reference}/cancel');
      if (!mounted) return;
      toast(context, r['message']?.toString() ?? 'Location annulée.');
      setState(() => _r = Map<String, dynamic>.from(r['rental'] as Map));
      context.read<Session>().refresh();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  String _hint(Map r) => switch (r['status']) {
        'pending' => 'Nous vérifions la disponibilité du véhicule. Vous serez prévenu dès que la réservation est confirmée.',
        'confirmed' => r['with_driver'] == true
            ? 'Réservation confirmée. Votre chauffeur vous retrouve au point de prise.'
            : 'Réservation confirmée. Pensez à votre permis et à votre pièce d\'identité.',
        'ongoing' => 'Bonne route ! Rendez le véhicule avec le même niveau de carburant.',
        'completed' => 'Merci pour votre confiance.',
        _ => (r['reason'] ?? '').toString(),
      };

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Scaffold(
      backgroundColor: Y.brume,
      appBar: AppBar(title: Text(r?['vehicle']?['name']?.toString() ?? 'Location')),
      body: r == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Row(children: [
                  StatusPill(status: _pill(r['status']?.toString()), label: r['status_label'].toString()),
                  const Spacer(),
                  Text(r['reference'].toString(), style: const TextStyle(color: Y.ardoise)),
                ]),
                const SizedBox(height: 10),
                Text(_hint(r), style: const TextStyle(height: 1.4)),
                if (r['refunded_label'] != null) Text('${r['refunded_label']} remboursés sur votre portefeuille.'),
                const SizedBox(height: 12),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _Line('Début', _date(DateTime.parse(r['starts_at']).toLocal())),
                    _Line('Retour', _date(DateTime.parse(r['ends_at']).toLocal())),
                    _Line(r['pickup_mode'] == 'delivery' ? 'Livraison' : 'Prise', r['pickup_address']?.toString() ?? ''),
                    _Line('Formule', r['with_driver'] == true ? 'Avec chauffeur' : 'Sans chauffeur'),
                    if (r['driver'] != null) _Line('Chauffeur', '${r['driver']['name']} · ${r['driver']['phone']}'),
                  ]),
                ),
                const SizedBox(height: 12),
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final l in (r['lines'] as List)) Row(children: [Expanded(child: Text(l[0].toString())), Text(l[1].toString())]),
                    const Divider(),
                    Row(children: [
                      const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700))),
                      Text(r['total_label'].toString(), style: const TextStyle(fontFamily: Y.display, fontSize: 18)),
                    ]),
                    Text(r['payment_label'].toString(), style: const TextStyle(color: Y.ardoise)),
                    if (r['deposit_label'] != null && ['pending', 'confirmed'].contains(r['status']))
                      Text('Caution de ${r['deposit_label']} à la remise, rendue au retour.', style: const TextStyle(color: Y.ardoise)),
                  ]),
                ),
                if (r['cancellable'] == true) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(onPressed: _cancel, style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)), child: const Text('Annuler la location')),
                  const SizedBox(height: 6),
                  Text(r['cancel_fee_label'] != null ? 'Annulation tardive : ${r['cancel_fee_label']} retenus.' : 'Annulation gratuite pour l\'instant.',
                      textAlign: TextAlign.center, style: const TextStyle(color: Y.ardoise, fontSize: 13)),
                ],
              ]),
            ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 90, child: Text(label, style: const TextStyle(color: Y.ardoise))),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}
