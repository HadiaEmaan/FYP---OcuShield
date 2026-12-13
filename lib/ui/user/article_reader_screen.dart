import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../providers/app_providers.dart';
import '../../services/tts_service.dart';
import '../widgets.dart';

class ArticleReaderScreen extends ConsumerStatefulWidget {
  const ArticleReaderScreen({super.key, this.extra});

  final Object? extra;

  @override
  ConsumerState<ArticleReaderScreen> createState() =>
      _ArticleReaderScreenState();
}

class _ArticleReaderScreenState extends ConsumerState<ArticleReaderScreen> {
  late Future<_GuidesByLanguage> guidesFuture;

  @override
  void initState() {
    super.initState();
    guidesFuture = _loadGuides();
  }

  @override
  Widget build(BuildContext context) {
    final language = ref.watch(languageProvider);
    final values = widget.extra is Map
        ? Map<String, dynamic>.from(widget.extra! as Map)
        : <String, dynamic>{};
    final titleKey = values['titleKey']?.toString() ?? 'eye_care_guide';
    final guideId = values['guideId']?.toString();
    final title = AppStrings.tr(language, titleKey);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: guideId == null
          ? _legacyBody(language, title, values['bodyKey']?.toString())
          : FutureBuilder<_GuidesByLanguage>(
              future: guidesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _contentError(language, snapshot.error!);
                }
                final allGuides = snapshot.data!;
                final localizedGuides = allGuides[language];
                final article =
                    localizedGuides?[guideId] ?? allGuides['en']?[guideId];
                if (article == null) {
                  return _contentError(
                    language,
                    FormatException('No guide content found for "$guideId".'),
                  );
                }
                return _articleBody(
                  language: language,
                  title: title,
                  article: article,
                  isTranslated: localizedGuides?.containsKey(guideId) ?? false,
                );
              },
            ),
    );
  }

  Widget _legacyBody(String language, String title, String? bodyKey) {
    final body = AppStrings.tr(language, bodyKey ?? 'guide_digital_body');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _articleTitle(title),
              const SizedBox(height: 12),
              Text(body, style: const TextStyle(height: 1.6, fontSize: 16)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => _speak(language, title, [body]),
          icon: const Icon(Icons.play_arrow),
          label: Text(AppStrings.tr(language, 'listen')),
        ),
      ],
    );
  }

  Widget _articleBody({
    required String language,
    required String title,
    required _GuideArticle article,
    required bool isTranslated,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!isTranslated) ...[
          OcuCard(
            child: Text(
              AppStrings.tr(language, 'guide_translation_note'),
              style: const TextStyle(
                color: AppColors.caption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _GuideIllustration(guideId: article.id, caption: article.visualCaption),
        const SizedBox(height: 12),
        for (final section in article.sections) ...[
          OcuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.heading,
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  section.body,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 16,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        OcuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings.tr(language, 'guide_sources'),
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              for (final source in article.sources)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    onTap: () => _openSource(language, source),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.open_in_new,
                            color: AppColors.royalBlue,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              source.title,
                              style: const TextStyle(
                                color: AppColors.royalBlue,
                                decoration: TextDecoration.underline,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: isTranslated
              ? () => _speak(language, title, [
                  for (final section in article.sections)
                    '${section.heading}. ${section.body}',
                ])
              : null,
          icon: const Icon(Icons.play_arrow),
          label: Text(AppStrings.tr(language, 'listen')),
        ),
      ],
    );
  }

  Widget _contentError(String language, Object error) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OcuCard(
          child: Text(
            AppStrings.format(language, 'guide_load_error', {
              'error': error.toString(),
            }),
            style: const TextStyle(color: AppColors.severe),
          ),
        ),
      ],
    );
  }

  Widget _articleTitle(String title) => Text(
    title,
    style: const TextStyle(
      color: AppColors.navy,
      fontSize: 24,
      fontWeight: FontWeight.w900,
    ),
  );

  Future<void> _speak(
    String language,
    String title,
    List<String> paragraphs,
  ) async {
    try {
      await TtsService.instance.initialize(
        language: language,
        speed: ref.read(speechSpeedProvider),
        voiceName: ref.read(voiceNameProvider),
      );
      await TtsService.instance.speak('$title. ${paragraphs.join('. ')}');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.format(language, 'voice_playback_failed', {
              'error': error.toString(),
            }),
          ),
        ),
      );
    }
  }

  Future<void> _openSource(String language, _GuideSource source) async {
    try {
      final opened = await launchUrl(
        source.uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('The source link could not be opened.');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.format(language, 'guide_source_open_failed', {
              'error': error.toString(),
            }),
          ),
        ),
      );
    }
  }

  Future<_GuidesByLanguage> _loadGuides() async {
    final json = await rootBundle.loadString(
      'assets/library/articles_localized.json',
    );
    final root = _stringMap(jsonDecode(json), 'guide document');
    final result = <String, Map<String, _GuideArticle>>{};
    for (final languageEntry in root.entries) {
      final languageMap = _stringMap(
        languageEntry.value,
        'guides for ${languageEntry.key}',
      );
      result[languageEntry.key] = {
        for (final entry in languageMap.entries)
          entry.key: _GuideArticle.fromJson(entry.key, entry.value),
      };
    }
    if (!result.containsKey('en')) {
      throw const FormatException('The guide document must include English.');
    }
    return result;
  }
}

class _GuideIllustration extends StatelessWidget {
  const _GuideIllustration({required this.guideId, required this.caption});

  final String guideId;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final visual = switch (guideId) {
      'digital_strain' => (
        Icons.monitor_outlined,
        Icons.remove_red_eye_outlined,
        AppColors.royalBlue,
      ),
      'ocular_redness' => (
        Icons.remove_red_eye_outlined,
        Icons.warning_amber_outlined,
        AppColors.warning,
      ),
      'break_rule' => (
        Icons.devices_outlined,
        Icons.timer_outlined,
        AppColors.royalBlue,
      ),
      'dry_eye' => (
        Icons.water_drop_outlined,
        Icons.remove_red_eye_outlined,
        AppColors.sky,
      ),
      'screen_ergonomics' => (
        Icons.desktop_windows_outlined,
        Icons.accessibility_new,
        AppColors.royalBlue,
      ),
      _ => (
        Icons.remove_red_eye_outlined,
        Icons.medical_services_outlined,
        AppColors.royalBlue,
      ),
    };

    return OcuCard(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _visualIcon(visual.$1, visual.$3),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Icon(Icons.add, color: AppColors.caption),
              ),
              _visualIcon(visual.$2, visual.$3),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            caption,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.caption,
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _visualIcon(IconData icon, Color color) => CircleAvatar(
    radius: 34,
    backgroundColor: color.withValues(alpha: .12),
    child: Icon(icon, size: 36, color: color),
  );
}

class _GuideArticle {
  const _GuideArticle({
    required this.id,
    required this.visualCaption,
    required this.sections,
    required this.sources,
  });

  final String id;
  final String visualCaption;
  final List<_GuideSection> sections;
  final List<_GuideSource> sources;

  factory _GuideArticle.fromJson(String id, Object? value) {
    final map = _stringMap(value, 'guide "$id"');
    final caption = map['visualCaption'];
    if (caption is! String || caption.trim().isEmpty) {
      throw FormatException('Guide "$id" has no illustration caption.');
    }
    final rawSections = map['sections'];
    if (rawSections is! List || rawSections.isEmpty) {
      throw FormatException('Guide "$id" has no sections.');
    }
    final rawSources = map['sources'];
    if (rawSources is! List || rawSources.isEmpty) {
      throw FormatException('Guide "$id" has no cited sources.');
    }
    return _GuideArticle(
      id: id,
      visualCaption: caption,
      sections: [
        for (var index = 0; index < rawSections.length; index++)
          _GuideSection.fromJson(rawSections[index], 'section $index in "$id"'),
      ],
      sources: [
        for (var index = 0; index < rawSources.length; index++)
          _GuideSource.fromJson(rawSources[index], 'source $index in "$id"'),
      ],
    );
  }
}

class _GuideSection {
  const _GuideSection({required this.heading, required this.body});

  final String heading;
  final String body;

  factory _GuideSection.fromJson(Object? value, String fieldName) {
    final map = _stringMap(value, fieldName);
    return _GuideSection(
      heading: _requiredString(map, 'heading', fieldName),
      body: _requiredString(map, 'body', fieldName),
    );
  }
}

class _GuideSource {
  const _GuideSource({required this.title, required this.uri});

  final String title;
  final Uri uri;

  factory _GuideSource.fromJson(Object? value, String fieldName) {
    final map = _stringMap(value, fieldName);
    final title = _requiredString(map, 'title', fieldName);
    final rawUrl = _requiredString(map, 'url', fieldName);
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw FormatException('$fieldName must use a valid HTTPS URL.');
    }
    return _GuideSource(title: title, uri: uri);
  }
}

typedef _GuidesByLanguage = Map<String, Map<String, _GuideArticle>>;

Map<String, dynamic> _stringMap(Object? value, String fieldName) {
  if (value is! Map) {
    throw FormatException('$fieldName must be a JSON object.');
  }
  return {for (final entry in value.entries) entry.key.toString(): entry.value};
}

String _requiredString(Map<String, dynamic> map, String key, String fieldName) {
  final value = map[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$fieldName is missing "$key".');
  }
  return value;
}
