import 'widgets/feedback_dialog.dart';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'screens/walk_screen.dart';
import 'screens/places_screen.dart';
import 'screens/guide_screen.dart';
import 'widgets/place_card.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QuietRouteApp());
}

class QuietRouteApp extends StatelessWidget {
  const QuietRouteApp({super.key, this.state});
  final AppState? state;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Quietly',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Color(0xFFF7F6EF),
        indicatorColor: Color(0xFFDDE7B8),
      ),
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: forest,
        primary: forest,
        surface: const Color(0xFFF7F9F4),
      ),
      scaffoldBackgroundColor: const Color(0xFFF7F6EF),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF7F9F4),
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xFFE0E7DA)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFDCE4D5)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFDCE4D5)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    ),
    home: AppShell(state: state),
  );
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.state});
  final AppState? state;
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final AppState state;
  int tab = 0;
  @override
  void initState() {
    super.initState();
    state = widget.state ?? AppState();
    if (!state.loaded) state.load();
  }

  @override
  void dispose() {
    if (widget.state == null) state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Scaffold(
      appBar: tab == 0
          ? null
          : AppBar(
              title: const Row(
                children: [
                  Icon(Icons.spa_outlined, color: forest),
                  SizedBox(width: 10),
                  Text(
                    'quietly',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  onPressed: () => showFeedback(context),
                  tooltip: 'Обратная связь',
                  icon: const Icon(Icons.chat_bubble_outline),
                ),
                IconButton(
                  onPressed: () => showAbout(context),
                  tooltip: 'О проекте и данных',
                  icon: const Icon(Icons.info_outline),
                ),
              ],
            ),
      body: SafeArea(
        top: tab != 0,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tab == 0 ? 1280 : 720),
            child: state.loadError != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(state.loadError!),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: state.load,
                          child: const Text('Повторить'),
                        ),
                      ],
                    ),
                  )
                : !state.loaded
                ? const Center(child: CircularProgressIndicator())
                : Column(
                    children: [
                      if (state.storageError != null)
                        MaterialBanner(
                          content: Text(state.storageError!),
                          actions: [
                            TextButton(
                              onPressed: () {
                                state.storageError = null;
                                state.invalidate();
                              },
                              child: const Text('Понятно'),
                            ),
                          ],
                        ),
                      Expanded(
                        child: switch (tab) {
                          0 => WalkScreen(
                            state: state,
                            openGuide: () => setState(() => tab = 3),
                            openPlaces: () => setState(() => tab = 1),
                          ),
                          1 => PlacesScreen(
                            key: const ValueKey('all'),
                            state: state,
                          ),
                          2 => PlacesScreen(
                            key: const ValueKey('saved'),
                            state: state,
                            saved: true,
                          ),
                          _ => GuideScreen(state: state),
                        },
                      ),
                    ],
                  ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Главная',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Места',
          ),
          NavigationDestination(
            icon: Icon(Icons.favorite_border),
            selectedIcon: Icon(Icons.favorite),
            label: 'Избранное',
          ),
          NavigationDestination(
            icon: Icon(Icons.headphones_outlined),
            selectedIcon: Icon(Icons.headphones),
            label: 'Гид',
          ),
        ],
      ),
    ),
  );
}

void showAbout(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (ctx) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .8,
    builder: (ctx, controller) => ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
      children: [
        const Text(
          'Меньше шума.\nБольше Москвы.',
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 20),
        const Text('Городской гид • 0.7.0', style: TextStyle(color: muted)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => showFeedback(ctx),
          icon: const Icon(Icons.chat_bubble_outline),
          label: const Text('Оставить отзыв'),
        ),
        const SizedBox(height: 20),
        const Text(
          'Расширенная коллекция Москвы',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'В коллекции — парки, сады, кофейни, галереи, читальни и набережные. Станции метро внутри МКАД доступны как начало прогулки. Для каждой новой записи сохранены адрес, происхождение координат и ссылки на источники. Подтверждения тишины отмечены отдельно: каталог не гарантирует тишину в любом месте и в любое время.',
          style: TextStyle(height: 1.7),
        ),
        const SizedBox(height: 20),
        const Text(
          'Как выбирается путь',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Пешеходный путь запрашивается у демонстрационного сервиса FOSSGIS по OpenStreetMap. Сначала строится кратчайший пешеходный путь. Приложение показывает все места в выбранном радиусе от него, а остановки вы отмечаете сами. Набережные входят в общую подборку. Длина и время пересчитываются после выбора; ориентир километража помогает сравнить прогулку с вашими планами. Полноценная оптимизация шума на каждой улице ещё не реализована. Входы и доступ к территориям не проверены.',
          style: TextStyle(height: 1.7),
        ),
        const SizedBox(height: 20),
        const Text(
          'Ваши данные',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Коллекция включена в приложение. Избранное и выбранные остановки сохраняются на устройстве. Серверной синхронизации и учётной записи нет. Для карты и пути требуется интернет. Сервисам карты и маршрутов передаются сетевые запросы с координатами отображаемой области и выбранного пути. Геопозиция запрашивается только по вашей кнопке во время прогулки, обрабатывается на устройстве и не сохраняется в истории. При следовании за положением подложка карты получает запросы для текущей области. При сворачивании сопровождение встаёт на паузу.',
          style: TextStyle(height: 1.7),
        ),
        const SizedBox(height: 20),
        const Text(
          'Гид и обновления',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        const Text(
          'Гид даёт короткие подсказки у выбранных мест и поворотов. Бесплатный русский нейроголос Piper работает на локальном сервере. Ключи и платные API не используются. Реплики проходят очистку от служебной разметки. Текст и геопозиция не отправляются в облачный сервис озвучки; также можно читать. Источники указаны в карточках. Автоматического обновления отзывов пока нет. Расширение базы — 18 декабря 2026 года. Адреса и координаты сверены с открытыми справочниками; это не проверка на местности.',
          style: TextStyle(height: 1.7),
        ),
        const SizedBox(height: 20),
        const Text(
          'Станции — справочник API hh.ru; граница МКАД — moscow-geo. Парки и музеи — Культура.РФ; районные зелёные зоны — зеркало городского реестра на Москваере. Адреса кофеен — сайты заведений и «Кофейная карта». Геокодирование — Nominatim / Photon. © OpenStreetMap contributors. Маршруты — FOSSGIS / OSRM. Фото Москвы — Keith Ruffles, CC BY 3.0. В оформлении использованы кадрирование и цветовой слой.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        TextButton(
          onPressed: () async {
            await launchUrl(
              Uri.parse(
                'https://commons.wikimedia.org/wiki/File:Moscow_River_and_the_Kremlin_-_panoramio.jpg',
              ),
              mode: LaunchMode.externalApplication,
            );
          },
          child: const Text('Источник фотографии'),
        ),
        TextButton(
          onPressed: () async {
            await launchUrl(
              Uri.parse('https://creativecommons.org/licenses/by/3.0/'),
              mode: LaunchMode.externalApplication,
            );
          },
          child: const Text('Лицензия фотографии · CC BY 3.0'),
        ),
      ],
    ),
  ),
);
