import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme.dart';
import '../../core/localization.dart';
import '../../providers/app_providers.dart';

class HospitalPlace {
  HospitalPlace({
    required this.name,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.phone,
  });

  final String name;
  final String address;
  final double latitude;
  final double longitude;
  final String phone;
}

class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({super.key});

  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  final MapController mapController = MapController();
  final searchController = TextEditingController();
  LatLng selected = const LatLng(31.5204, 74.3587);
  List<HospitalPlace> hospitals = [];
  bool loading = false;
  String? error;
  int hospitalRequest = 0;

  String _locationError(Object error) {
    final message = error.toString().replaceAll('Exception: ', '');
    final key = switch (message) {
      'GPS is disabled' => 'gps_disabled',
      'Location permission is required' => 'location_permission_required',
      'Location search failed' => 'location_search_failed',
      'No location found' => 'no_location_found',
      'Could not retrieve nearby hospitals' => 'hospital_search_failed',
      _ => null,
    };
    return key == null
        ? message
        : AppStrings.tr(ref.read(languageProvider), key);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _detectLocation());
  }

  Future<void> _detectLocation() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) throw Exception('GPS is disabled');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw Exception('Location permission is required');
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      await _setLocation(
        LatLng(position.latitude, position.longitude),
        moveMap: true,
      );
    } catch (e) {
      if (mounted) {
        setState(() => error = _locationError(e));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _search() async {
    final query = searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/search'
        '?format=json&limit=1&q=${Uri.encodeComponent(query)}',
      );
      final response = await http.get(
        uri,
        headers: const {'User-Agent': 'OcuShield/1.0'},
      );
      if (response.statusCode != 200) {
        throw Exception('Location search failed');
      }
      final results = jsonDecode(response.body) as List<dynamic>;
      if (results.isEmpty) throw Exception('No location found');
      final item = results.first as Map<String, dynamic>;
      await _setLocation(
        LatLng(
          double.parse(item['lat'].toString()),
          double.parse(item['lon'].toString()),
        ),
        moveMap: true,
      );
    } catch (e) {
      if (mounted) {
        setState(() => error = _locationError(e));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _setLocation(LatLng location, {bool moveMap = false}) async {
    setState(() => selected = location);
    if (moveMap) mapController.move(location, 14);
    await _loadHospitals(location);
  }

  Future<void> _loadHospitals(LatLng location) async {
    final request = ++hospitalRequest;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      const radius = 8000;
      final query =
          '[out:json];('
          'nwr["amenity"="hospital"](around:$radius,${location.latitude},${location.longitude});'
          'nwr["healthcare"~"^(clinic|doctor|hospital)\$"]'
          '["healthcare:speciality"~"(eye|ophthalm)",i]'
          '(around:$radius,${location.latitude},${location.longitude});'
          ');out center 30;';
      final response = await http.post(
        Uri.parse('https://overpass-api.de/api/interpreter'),
        headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {'data': query},
      );
      if (response.statusCode != 200) {
        throw Exception('Could not retrieve nearby hospitals');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final elements = (data['elements'] as List<dynamic>? ?? []);
      final places = <HospitalPlace>[];
      final seen = <String>{};
      for (final element in elements) {
        final map = element as Map<String, dynamic>;
        final center = map['center'] as Map<String, dynamic>?;
        final lat = ((map['lat'] ?? center?['lat']) as num?)?.toDouble();
        final lon = ((map['lon'] ?? center?['lon']) as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        final tags = map['tags'] as Map<String, dynamic>? ?? {};
        final name = tags['name']?.toString().trim() ?? '';
        final elementId = '${map['type']}:${map['id']}';
        if (name.isEmpty || !seen.add(elementId)) continue;
        final address =
            [
                  tags['addr:housenumber'],
                  tags['addr:street'],
                  tags['addr:suburb'],
                  tags['addr:city'],
                  tags['addr:state'],
                  tags['addr:postcode'],
                ]
                .where((value) => value != null && value.toString().isNotEmpty)
                .map((value) => value.toString())
                .join(', ');
        places.add(
          HospitalPlace(
            name: name,
            address: address,
            latitude: lat,
            longitude: lon,
            phone:
                tags['phone']?.toString() ??
                tags['contact:phone']?.toString() ??
                '',
          ),
        );
      }
      places.sort((a, b) {
        final da = Geolocator.distanceBetween(
          location.latitude,
          location.longitude,
          a.latitude,
          a.longitude,
        );
        final db = Geolocator.distanceBetween(
          location.latitude,
          location.longitude,
          b.latitude,
          b.longitude,
        );
        return da.compareTo(db);
      });
      if (mounted && request == hospitalRequest) {
        setState(() {
          hospitals = places.take(30).toList();
          error = null;
        });
      }
    } catch (e) {
      if (mounted && request == hospitalRequest) {
        setState(() => error = _locationError(e));
      }
    } finally {
      if (mounted && request == hospitalRequest) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> _confirm() async {
    final prefs = ref.read(preferencesProvider);
    await prefs.setDouble('location_latitude', selected.latitude);
    await prefs.setDouble('location_longitude', selected.longitude);
    await prefs.setString(
      'location_label',
      '${selected.latitude.toStringAsFixed(5)}, ${selected.longitude.toStringAsFixed(5)}',
    );
    ref.read(latitudeProvider.notifier).state = selected.latitude;
    ref.read(longitudeProvider.notifier).state = selected.longitude;
    ref.read(cityProvider.notifier).state =
        '${selected.latitude.toStringAsFixed(5)}, ${selected.longitude.toStringAsFixed(5)}';
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.tr(language, 'select_location'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    decoration: InputDecoration(
                      hintText: AppStrings.tr(language, 'search_address'),
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _detectLocation,
                  icon: const Icon(Icons.my_location),
                  tooltip: AppStrings.tr(language, 'use_current_location'),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 280,
            child: FlutterMap(
              mapController: mapController,
              options: MapOptions(
                initialCenter: selected,
                initialZoom: 13,
                onTap: (_, point) => _setLocation(point),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.ocushield.app',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: selected,
                      width: 44,
                      height: 44,
                      child: const Icon(
                        Icons.location_on,
                        color: AppColors.severe,
                        size: 44,
                      ),
                    ),
                    ...hospitals.map(
                      (hospital) => Marker(
                        point: LatLng(hospital.latitude, hospital.longitude),
                        width: 38,
                        height: 38,
                        child: GestureDetector(
                          onTap: () => _showHospitalDetails(hospital),
                          child: const Icon(
                            Icons.local_hospital,
                            color: AppColors.royalBlue,
                            size: 38,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                error!,
                style: const TextStyle(color: AppColors.severe),
              ),
            ),
          Expanded(
            child: hospitals.isEmpty
                ? Center(
                    child: loading
                        ? const CircularProgressIndicator()
                        : Text(
                            error == null
                                ? AppStrings.tr(
                                    ref.watch(languageProvider),
                                    'no_hospitals',
                                  )
                                : AppStrings.tr(
                                    language,
                                    'hospital_search_failed',
                                  ),
                            style: TextStyle(
                              color: error == null
                                  ? AppColors.caption
                                  : AppColors.severe,
                            ),
                          ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: hospitals.length,
                    itemBuilder: (_, index) {
                      final hospital = hospitals[index];
                      final distance = Geolocator.distanceBetween(
                        selected.latitude,
                        selected.longitude,
                        hospital.latitude,
                        hospital.longitude,
                      );
                      return Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.local_hospital,
                            color: AppColors.royalBlue,
                          ),
                          title: Text(hospital.name),
                          subtitle: Text(
                            '${hospital.address.isEmpty ? AppStrings.tr(language, 'address_unavailable') : hospital.address}\n'
                            '${distance < 1000 ? '${distance.round()} m' : '${(distance / 1000).toStringAsFixed(1)} km'}'
                            '${hospital.phone.isEmpty ? '' : ' • ${hospital.phone}'}',
                          ),
                          isThreeLine: true,
                          trailing: IconButton(
                            tooltip: AppStrings.tr(language, 'directions'),
                            icon: const Icon(Icons.directions),
                            onPressed: () async {
                              final uri = Uri.parse(
                                'https://www.google.com/maps/dir/?api=1'
                                '&destination=${hospital.latitude},${hospital.longitude}',
                              );
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: FilledButton.icon(
              onPressed: loading ? null : _confirm,
              icon: const Icon(Icons.check),
              label: Text(AppStrings.tr(language, 'confirm_location')),
            ),
          ),
        ],
      ),
    );
  }

  void _showHospitalDetails(HospitalPlace hospital) {
    final language = ref.read(languageProvider);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hospital.name,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                hospital.address.isEmpty
                    ? AppStrings.tr(language, 'address_not_listed')
                    : hospital.address,
              ),
              if (hospital.phone.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '${AppStrings.tr(language, 'contact')}: ${hospital.phone}',
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () async {
                  final uri = Uri.parse(
                    'https://www.google.com/maps/dir/?api=1'
                    '&destination=${hospital.latitude},${hospital.longitude}',
                  );
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.directions),
                label: Text(AppStrings.tr(language, 'directions')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
