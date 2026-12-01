// Configuração do robô de WhatsApp (GET/PUT /api/business/bot-settings).
// O PUT recebe o objeto inteiro, então o painel sempre manda tudo de volta,
// inclusive o que esta versão não edita.

class Promotion {
  final String title;
  final String? description;
  final int discountPercent;
  final List<int> weekdays; // 0 = domingo; vazio = todos os dias
  final List<String> serviceIds; // vazio = todos os serviços
  final bool active;

  const Promotion({
    required this.title,
    this.description,
    this.discountPercent = 10,
    this.weekdays = const [],
    this.serviceIds = const [],
    this.active = true,
  });

  factory Promotion.fromJson(Map<String, dynamic> j) => Promotion(
        title: (j['title'] ?? '').toString(),
        description: j['description'] as String?,
        discountPercent: (j['discountPercent'] as num?)?.toInt() ?? 0,
        weekdays: [for (final d in (j['weekdays'] as List? ?? const [])) (d as num).toInt()],
        serviceIds: [for (final s in (j['serviceIds'] as List? ?? const [])) s.toString()],
        active: j['active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'description': description,
        'discountPercent': discountPercent,
        'weekdays': weekdays,
        'serviceIds': serviceIds,
        'active': active,
      };

  Promotion copyWith({String? title, int? discountPercent, List<int>? weekdays, List<String>? serviceIds, bool? active}) => Promotion(
        title: title ?? this.title,
        description: description,
        discountPercent: discountPercent ?? this.discountPercent,
        weekdays: weekdays ?? this.weekdays,
        serviceIds: serviceIds ?? this.serviceIds,
        active: active ?? this.active,
      );
}

class FaqItem {
  final String keywords;
  final String answer;
  const FaqItem({required this.keywords, required this.answer});

  factory FaqItem.fromJson(Map<String, dynamic> j) =>
      FaqItem(keywords: (j['keywords'] ?? '').toString(), answer: (j['answer'] ?? '').toString());

  Map<String, dynamic> toJson() => {'keywords': keywords, 'answer': answer};
}

class BotSettings {
  final Map<String, dynamic> raw; // o objeto como veio da API
  const BotSettings(this.raw);

  static const segments = <({String value, String label})>[
    (value: 'barbearia', label: 'Barbearia'),
    (value: 'salao', label: 'Salão de beleza'),
    (value: 'manicure', label: 'Manicure e esmalteria'),
    (value: 'estetica', label: 'Estética'),
    (value: 'clinica', label: 'Clínica e consultório'),
    (value: 'pet', label: 'Pet shop'),
    (value: 'tatuagem', label: 'Estúdio de tatuagem'),
    (value: 'outro', label: 'Outro'),
  ];

  bool get enabled => raw['enabled'] as bool? ?? true;
  bool get upsell => raw['upsell'] as bool? ?? true;
  String get segment => (raw['segment'] ?? 'barbearia').toString();
  String text(String key) => (raw[key] ?? '').toString();

  List<Promotion> get promotions => [
        for (final p in (raw['promotions'] as List? ?? const []))
          if (p is Map) Promotion.fromJson(p.cast<String, dynamic>()),
      ];

  List<FaqItem> get faq => [
        for (final f in (raw['faq'] as List? ?? const []))
          if (f is Map) FaqItem.fromJson(f.cast<String, dynamic>()),
      ];

  Map<String, dynamic> get appearance =>
      (raw['appearance'] as Map?)?.cast<String, dynamic>() ??
      const {'palette': null, 'primaryColor': null, 'logoUrl': null, 'displayName': null};

  BotSettings copyWith(Map<String, dynamic> changes) => BotSettings({...raw, ...changes});
}

// GET /api/bot/connection
class BotConnection {
  final String provider; // evolution | none
  final String state; // open, connecting, close, not_created, unreachable, not_configured
  final String? number;
  const BotConnection({required this.provider, required this.state, this.number});

  factory BotConnection.fromJson(Map<String, dynamic> j) => BotConnection(
        provider: (j['provider'] ?? 'none').toString(),
        state: (j['state'] ?? 'unknown').toString(),
        number: j['number'] as String?,
      );

  bool get configured => provider != 'none';
  bool get connected => state == 'open';

  String get label => switch (state) {
        'open' => 'Conectado',
        'connecting' => 'Conectando',
        'close' => 'Desconectado',
        'not_created' => 'Nunca conectado',
        'unreachable' => 'Serviço fora do ar',
        'not_configured' => 'Não configurado neste servidor',
        _ => 'Estado desconhecido',
      };
}
