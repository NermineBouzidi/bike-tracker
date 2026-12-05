import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/ble/bike_connection.dart';
import '../widgets/map_tiles.dart';
import 'pair_device_screen.dart';

// Same soft palette as the other screens
const Color _ink = Color(0xFF1E2B1C);
const Color _muted = Color(0xFF6F7D6A);
const Color _sage = Color(0xFFBFD4AC);
const Color _accent = Color(0xFFB6E35C);
const Color _ok = Color(0xFF3FA34D);
const Color _warn = Color(0xFFE0A31A);

/// Shows where the BIKE is (GPS of the tracker, received over Bluetooth),
/// not where the phone is.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with SingleTickerProviderStateMixin {
  final _conn = BikeConnection.instance;
  final _map = MapController();

  static const _fallback = LatLng(36.8065, 10.1815); // only until a record arrives
  static const _maxTrail = 600;

  late final AnimationController _pulse;
  final List<LatLng> _trail = [];
  DateTime? _lastRecord;
  bool _ready = false;
  bool _follow = true;
  bool _mph = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _mph = p.getInt('pref_units') == 1);
    });
    MapTiles.ensureLoaded();
    MapTiles.style.addListener(_onStyle);
    _conn.addListener(_onBike);
    _onBike(); // the bike may already have sent a position
  }

  @override
  void dispose() {
    MapTiles.style.removeListener(_onStyle);
    _conn.removeListener(_onBike);
    _pulse.dispose();
    _map.dispose();
    super.dispose();
  }

  void _onStyle() {
    if (mounted) setState(() {});
  }

  void _onBike() {
    final r = _conn.last;
    if (r == null) {
      _trail.clear(); // bike forgotten
      _lastRecord = null;
      return;
    }
    if (_lastRecord == r.time) return;
    _lastRecord = r.time;

    final p = LatLng(r.lat, r.lng);
    if (_trail.isEmpty || _trail.last != p) {
      _trail.add(p);
      if (_trail.length > _maxTrail) _trail.removeAt(0);
    }
    if (_follow && _ready) _map.move(p, _map.camera.zoom);
  }

  void _recenter() {
    final r = _conn.last;
    if (r == null || !_ready) return;
    setState(() => _follow = true);
    _map.move(LatLng(r.lat, r.lng), 17);
  }

  void _zoom(double delta) {
    if (!_ready) return;
    _map.move(_map.camera.center, (_map.camera.zoom + delta).clamp(3.0, 18.0));
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _clock(DateTime t) =>
      '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';
  static String _ago(DateTime t) {
    final s = DateTime.now().difference(t).inSeconds;
    if (s < 2) return 'just now';
    if (s < 60) return '${s}s ago';
    return '${s ~/ 60} min ago';
  }

  static String _lat(double v) =>
      '${v.abs().toStringAsFixed(5)}° ${v >= 0 ? 'N' : 'S'}';
  static String _lng(double v) =>
      '${v.abs().toStringAsFixed(5)}° ${v >= 0 ? 'E' : 'W'}';

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _conn,
      builder: (context, _) {
        final r = _conn.last;
        final pos = r == null ? null : LatLng(r.lat, r.lng);

        return Stack(
          children: [
            Positioned.fill(
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: pos ?? _fallback,
                  initialZoom: pos == null ? 5 : 17,
                  minZoom: 3,
                  maxZoom: 18,
                  onMapReady: () {
                    _ready = true;
                    final p = _conn.last;
                    if (p != null) _map.move(LatLng(p.lat, p.lng), 17);
                  },
                  // Dragging the map stops the follow mode.
                  onPositionChanged: (camera, hasGesture) {
                    if (hasGesture && _follow) setState(() => _follow = false);
                  },
                ),
                children: [
                  MapTiles.layer(context, MapTiles.style.value),
                  if (_trail.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: List.of(_trail),
                          strokeWidth: 4,
                          color: _ink,
                          borderStrokeWidth: 3,
                          borderColor: _accent,
                        ),
                      ],
                    ),
                  if (pos != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: pos,
                          width: 70,
                          height: 70,
                          child: _BikeMarker(pulse: _pulse, live: _conn.gpsOk),
                        ),
                      ],
                    ),
                  RichAttributionWidget(
                    alignment: AttributionAlignment.bottomLeft,
                    attributions: MapTiles.attribution(MapTiles.style.value),
                  ),
                ],
              ),
            ),

            // Header
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Map',
                            style: TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (_conn.bikeName != null) ...[
                            const SizedBox(width: 8),
                            Container(width: 1, height: 14, color: _sage),
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 130),
                              child: Text(
                                _conn.bikeName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: _muted, fontSize: 13.5),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Spacer(),
                    Column(
                      children: [
                        _MapButton(
                          icon: Icons.my_location,
                          active: _follow && pos != null,
                          onTap: _recenter,
                        ),
                        const SizedBox(height: 10),
                        _MapButton(
                          icon: Icons.layers_outlined,
                          onTap: () => MapTiles.setStyle(
                              (MapTiles.style.value + 1) % MapTiles.names.length),
                        ),
                        const SizedBox(height: 10),
                        _MapButton(icon: Icons.add, onTap: () => _zoom(1)),
                        const SizedBox(height: 10),
                        _MapButton(icon: Icons.remove, onTap: () => _zoom(-1)),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Bottom card
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: _InfoCard(
                conn: _conn,
                mph: _mph,
                lat: r == null ? null : _lat(r.lat),
                lng: r == null ? null : _lng(r.lng),
                updated: _conn.lastArrival == null
                    ? null
                    : '${_clock(_conn.lastArrival!)} · ${_ago(_conn.lastArrival!)}',
                onPair: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const PairDeviceScreen()),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

// ===========================================================================
// Pieces
// ===========================================================================

class _BikeMarker extends StatelessWidget {
  const _BikeMarker({required this.pulse, required this.live});
  final Animation<double> pulse;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, __) {
        final t = live ? pulse.value : 0.0;
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 36 + 34 * t,
              height: 36 + 34 * t,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _accent.withValues(alpha: live ? 0.5 * (1 - t) : 0.25),
              ),
            ),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: _ink,
                shape: BoxShape.circle,
                border: Border.all(color: _accent, width: 2.5),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 8),
                ],
              ),
              child: const Icon(Icons.pedal_bike, color: _accent, size: 20),
            ),
          ],
        );
      },
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.onTap, this.active = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? _ink : Colors.white.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 20, color: active ? _accent : _ink),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.conn,
    required this.mph,
    required this.lat,
    required this.lng,
    required this.updated,
    required this.onPair,
  });

  final BikeConnection conn;
  final bool mph;
  final String? lat;
  final String? lng;
  final String? updated;
  final VoidCallback onPair;

  @override
  Widget build(BuildContext context) {
    final r = conn.last;
    final live = conn.gpsOk;

    final String title;
    final Color dot;
    if (!conn.hasBike) {
      title = 'No bike paired';
      dot = _muted;
    } else if (r == null) {
      title = conn.link == BikeLink.connected
          ? 'Waiting for GPS'
          : 'Waiting for the bike';
      dot = _warn;
    } else if (live) {
      title = 'Live position';
      dot = _ok;
    } else {
      title = 'Last known position';
      dot = _warn;
    }

    final speed = r == null ? null : (mph ? r.speedKmh * 0.621371 : r.speedKmh);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 16)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (speed != null)
                Text(
                  '${speed.toStringAsFixed(1)} ${mph ? 'mph' : 'km/h'}',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (!conn.hasBike)
            FilledButton(
              onPressed: onPair,
              style: FilledButton.styleFrom(
                backgroundColor: _ink,
                foregroundColor: _accent,
                minimumSize: const Size.fromHeight(50),
                shape: const StadiumBorder(),
              ),
              child: const Text('Pair bike'),
            )
          else
            Row(
              children: [
                _coord('Latitude', lat),
                _coord('Longitude', lng),
                _coord('Updated', updated, flex: 2),
              ],
            ),
        ],
      ),
    );
  }

  Widget _coord(String label, String? value, {int flex = 2}) => Expanded(
        flex: flex,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: _muted,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value ?? '--',
              maxLines: 2,
              style: const TextStyle(
                color: _ink,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
}