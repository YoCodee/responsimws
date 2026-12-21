import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_3d_controller/flutter_3d_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_helper.dart';

const _origin = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://auoojrptpgqznjbbyxwe.supabase.co',
);
bool isCourtModel(String? url) {
  const prefix = '$_origin/storage/v1/object/public/models_3d/';
  return url != null &&
      url.startsWith(prefix) &&
      RegExp(r'^[\w/-]+\.glb$').hasMatch(url.substring(prefix.length));
}

bool isBinamudaIndoor(Map<String, dynamic> court) =>
    court['type'] == 'indoor' &&
    (court['name'] == 'Bina Muda Court A (Utama)' ||
        court['model_3d_url'] ==
            '$_origin/storage/v1/object/public/models_3d/indoor-binamuda-v3.glb');

bool hasOutdoorPhoto(Map<String, dynamic> court) =>
    court['type'] == 'outdoor' &&
    court['name'] == 'Bina Muda Court B (Outdoor)';

// Keep the existing location_note readable for older app versions.
({String note, String floor, String facilities}) courtSpecs(String? value) {
  final lines = (value ?? '').split('\n');
  String field(String prefix) =>
      lines
          .where((l) => l.startsWith(prefix))
          .firstOrNull
          ?.substring(prefix.length)
          .trim() ??
      '';
  if (value == 'Area Utama Bina Muda - Lantai Standar & Tribun') {
    return (
      note: 'Area Utama Bina Muda',
      floor: 'Standar',
      facilities: 'Tribun',
    );
  }
  return (
    note: lines
        .where((l) => !l.startsWith('Lantai: ') && !l.startsWith('Fasilitas: '))
        .join('\n'),
    floor: field('Lantai: '),
    facilities: field('Fasilitas: '),
  );
}

class IndoorGallery extends StatefulWidget {
  const IndoorGallery({super.key});
  @override
  State<IndoorGallery> createState() => _IndoorGalleryState();
}

class _IndoorGalleryState extends State<IndoorGallery> {
  // Frame the original screenshots inside the photo area, excluding map controls.
  static const views = [
    ('game', 'Lapangan', .78, Alignment(0, .5)),
    ('hoop', 'Ring', .83, Alignment.topCenter),
    ('roof', 'Atap dan tribun', 1.0, Alignment.center),
    ('front', 'Fasad ilustrasi', 1.0, Alignment.center),
  ];
  final pages = PageController();
  int index = 0;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void change(int step) => pages.jumpToPage((index + step) % views.length);
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: PageView.builder(
          controller: pages,
          itemCount: views.length,
          onPageChanged: (value) => setState(() => index = value),
          itemBuilder: (context, i) {
            final view = views[i];
            final photo = FittedBox(
              fit: BoxFit.contain,
              child: ClipRect(
                child: Align(
                  heightFactor: view.$3,
                  widthFactor: view.$1 == 'game' ? .95 : 1,
                  alignment: view.$4,
                  child: Image.asset(
                    'assets/images/indoor-${view.$1}.png',
                    semanticLabel: view.$2,
                  ),
                ),
              ),
            );
            return InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => Dialog.fullscreen(
                  child: SafeArea(
                    child: Column(
                      children: [
                        const Align(
                          alignment: Alignment.centerRight,
                          child: CloseButton(),
                        ),
                        Expanded(
                          child: InteractiveViewer(
                            maxScale: 5,
                            child: SizedBox.expand(child: photo),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: photo,
            );
          },
        ),
      ),
      Row(
        children: [
          IconButton(
            tooltip: 'Foto sebelumnya',
            onPressed: () => change(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              '${index + 1}/${views.length} · ${views[index].$2}',
              textAlign: TextAlign.center,
            ),
          ),
          IconButton(
            tooltip: 'Foto berikutnya',
            onPressed: () => change(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    ],
  );
}

class CourtDetail extends StatefulWidget {
  const CourtDetail({super.key, required this.court});
  final Map<String, dynamic> court;
  @override
  State<CourtDetail> createState() => _CourtDetailState();
}

class _CourtDetailState extends State<CourtDetail> {
  Flutter3DController controller = Flutter3DController();
  Timer? timeout;
  int attempt = 0;
  bool loaded = false, failed = false;
  bool showPhoto = false;
  String? get remote => widget.court['model_3d_url'];
  bool get local => attempt > 0 || !isCourtModel(remote);

  @override
  void initState() {
    super.initState();
    watchLoad();
  }

  void watchLoad() {
    final current = attempt;
    timeout = Timer(const Duration(seconds: 15), () => fallback(current));
  }

  void fallback(int current) {
    if (!mounted || current != attempt || failed) return;
    timeout?.cancel();
    setState(() {
      loaded = false;
      if (local) {
        failed = true;
        return;
      }
      attempt++;
      controller = Flutter3DController();
      watchLoad();
    });
  }

  @override
  void dispose() {
    timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.court;
    final type = c['type'] == 'indoor' ? 'indoor' : 'outdoor';
    final current = attempt;
    final photo = c['image_url'] as String?;
    final indoor = isBinamudaIndoor(c);
    const unavailable = Center(child: Text('Pratinjau tidak tersedia.'));
    final specs = courtSpecs(c['location_note']);
    final fallbackImage = hasOutdoorPhoto(c)
        ? Image.asset(
            'assets/images/outdoor.png',
            fit: BoxFit.contain,
            semanticLabel: 'Foto lapangan outdoor',
          )
        : unavailable;
    return Scaffold(
      appBar: AppBar(title: const Text('Detail lapangan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(c['name'], style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: ColoredBox(
                color: AppTheme.surface,
                child: SizedBox(
                  height:
                      MediaQuery.sizeOf(context).height.clamp(480, 850) * .4,
                  child: IndexedStack(
                    sizing: StackFit.expand,
                    index: failed || showPhoto ? 0 : 1,
                    children: [
                      if (indoor)
                        const IndoorGallery()
                      else if (photo == null || photo.isEmpty)
                        fallbackImage
                      else
                        Image.network(
                          photo,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => fallbackImage,
                        ),
                      if (!failed)
                        Stack(
                          fit: StackFit.expand,
                          children: [
                            Flutter3DViewer(
                              key: ValueKey(current),
                              src: local ? 'assets/models/$type.glb' : remote!,
                              controller: controller,
                              enableTouch: true,
                              progressBarColor: AppTheme.primary,
                              onLoad: (_) {
                                if (!mounted || current != attempt || failed)
                                  return;
                                timeout?.cancel();
                                setState(() => loaded = true);
                                controller.setCameraTarget(
                                  0,
                                  indoor ? 2 : 1,
                                  0,
                                );
                                controller.setCameraOrbit(
                                  indoor ? 18 : 22,
                                  indoor ? 50 : 48,
                                  indoor ? 90 : 94,
                                );
                              },
                              onError: (_) => fallback(current),
                            ),
                            if (!loaded)
                              const IgnorePointer(
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (!failed) ...[
              if (indoor || hasOutdoorPhoto(c) || photo?.isNotEmpty == true)
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Model 3D'),
                      selected: !showPhoto,
                      onSelected: (_) => setState(() => showPhoto = false),
                    ),
                    ChoiceChip(
                      label: Text(indoor ? 'Foto (4)' : 'Foto'),
                      selected: showPhoto,
                      onSelected: (_) => setState(() => showPhoto = true),
                    ),
                  ],
                ),
            ],
            if (!failed && !showPhoto) ...[
              Text(
                'Ilustrasi 3D${local ? ' lokal' : ''} · Geser untuk memutar, cubit untuk zoom.',
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final view in [
                    // Target in metres, orbit radius in percent of framing distance.
                    ('Ring A', -12.4, 3.05, 0.0, 60.0, 75.0, 16.0),
                    ('Half Court', -7.0, 0.0, 0.0, 25.0, 38.0, 65.0),
                    if (indoor) ...[
                      ('Full View', 0.0, 2.0, 0.0, 18.0, 50.0, 90.0),
                      ('Tampak depan', 0.0, 4.0, -13.0, 180.0, 82.0, 51.0),
                      ('Tribun', 0.0, 3.0, -2.0, -28.0, 75.0, 24.0),
                    ] else
                      ('Full View', 0.0, 1.0, 0.0, 22.0, 48.0, 94.0),
                  ])
                    OutlinedButton(
                      onPressed: !loaded
                          ? null
                          : () {
                              controller.setCameraTarget(
                                view.$2,
                                view.$3,
                                view.$4,
                              );
                              controller.setCameraOrbit(
                                view.$5,
                                view.$6,
                                view.$7,
                              );
                            },
                      child: Text(view.$1),
                    ),
                ],
              ),
            ],
            const Divider(height: 32),
            Text(
              'Tentang lapangan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (specs.note.isNotEmpty) Text(specs.note),
            for (final item in [
              (Icons.layers_outlined, 'Lantai', specs.floor),
              (Icons.stadium_outlined, 'Fasilitas', specs.facilities),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(item.$1, color: AppTheme.primary),
                title: Text(item.$2),
                subtitle: Text(
                  item.$3.isEmpty ? 'Belum diinformasikan' : item.$3,
                ),
              ),
            const Divider(height: 32),
            Text('Harga sewa', style: Theme.of(context).textTheme.titleLarge),
            Text('Tarif reguler · ${formatRupiah(c['hourly_rate'])}/jam'),
            Text('Akhir pekan dan libur · ${formatRupiah(c['peak_rate'])}/jam'),
            if ((c['lighting_fee_per_hour'] ?? 0) > 0)
              Text(
                'Lampu mulai 18.00 WIB · ${formatRupiah(c['lighting_fee_per_hour'])}/jam',
              ),
          ],
        ),
      ),
    );
  }
}
