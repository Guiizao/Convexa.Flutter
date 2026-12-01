import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../core/formatters.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../components/buttons.dart';
import '../components/primitives.dart';
import 'agenda_screen.dart';

class NotificationsDialog extends StatelessWidget {
  const NotificationsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 78, Space.xxl, 0),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400, maxHeight: 520),
            child: const _NotificationsBody(),
          ),
        ),
      ),
    );
  }
}

class NotificationsSheet extends StatelessWidget {
  const NotificationsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: const _NotificationsBody(),
      ),
    );
  }
}

class _NotificationsBody extends StatelessWidget {
  const _NotificationsBody();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final items = state.notifications;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
                Space.xl, Space.xl, Space.md, Space.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Notificações',
                          style: AppType.h2.copyWith(color: c.t1)),
                      Text(
                        items.isEmpty
                            ? 'Tudo em dia'
                            : '${items.length} ${items.length == 1 ? 'aviso' : 'avisos'}',
                        style: AppType.caption.copyWith(color: c.t2),
                      ),
                    ],
                  ),
                ),
                AppIconButton(
                  icon: Icons.close_rounded,
                  size: 32,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),
          Container(height: 1, color: c.border),
          Flexible(
            child: items.isEmpty
                ? EmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'Nenhuma novidade',
                    message:
                        'Quando o agente fechar um horário novo ou um cliente cancelar, o aviso aparece aqui.',
                    padding: const EdgeInsets.all(Space.xxl),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(Space.md),
                    itemCount: items.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: Space.sm),
                    itemBuilder: (context, i) =>
                        _NotificationRow(notification: items[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _NotificationRow extends StatefulWidget {
  final AppNotification notification;
  const _NotificationRow({required this.notification});

  @override
  State<_NotificationRow> createState() => _NotificationRowState();
}

class _NotificationRowState extends State<_NotificationRow> {
  AppointmentStatus? _busy;

  AppNotification get n => widget.notification;

  // Confirmar ou recusar: a API grava o evento e o cliente recebe o aviso
  // no WhatsApp. Recusar libera o horário e oferece outro ao cliente.
  Future<void> _answer(AppointmentStatus status) async {
    setState(() => _busy = status);
    final error = await AppScope.read(context).answerBooking(n, status);
    if (!mounted) return;
    setState(() => _busy = null);
    final remarcou = n.kind == NotificationKind.rescheduled;
    _toast(error ??
        (status == AppointmentStatus.confirmed
            ? (remarcou ? 'Novo horário aceito. O cliente foi avisado no WhatsApp.' : 'Confirmado. O cliente foi avisado no WhatsApp.')
            : 'Recusado. O cliente foi avisado e pode marcar outro horário.'),
        error != null);
  }

  void _toast(String message, bool isError) {
    final c = context.colors;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(message, style: AppType.small.copyWith(color: c.t1)),
      backgroundColor: isError ? c.redWash : c.surf,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = AppScope.of(context);
    final appointment = n.appointment;
    // Pedido novo e remarcação feita pelo cliente esperam a resposta do dono.
    final remarcou = n.kind == NotificationKind.rescheduled;
    final pending = (n.kind == NotificationKind.newBooking || remarcou) &&
        appointment?.status == AppointmentStatus.scheduled;
    final cancelou = n.kind == NotificationKind.cancelled;
    final (icon, tint, wash) = switch (n.kind) {
      NotificationKind.cancelled => (Icons.event_busy_outlined, c.red, c.redWash),
      NotificationKind.rescheduled => (Icons.edit_calendar_outlined, c.amber, c.amberWash),
      NotificationKind.confirmed => (Icons.task_alt_rounded, c.primaryText, c.primaryWash),
      _ => (Icons.event_available_outlined, c.primaryText, c.primaryWash),
    };

    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: cancelou ? c.redWash : c.surf,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: cancelou ? c.red.withValues(alpha: 0.6) : n.read ? c.border : tint.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: wash,
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
                child: Icon(icon, size: 15, color: tint),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.title, style: AppType.h3.copyWith(color: cancelou ? c.red : c.t1)),
                    const SizedBox(height: 1),
                    Text(n.body, style: AppType.caption.copyWith(color: c.t2)),
                  ],
                ),
              ),
              Tooltip(
                message: 'Dispensar',
                child: InkWell(
                  onTap: () => state.dismissNotification(n.id),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(Icons.close_rounded, size: 14, color: c.t3),
                  ),
                ),
              ),
            ],
          ),
          if (appointment != null) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(Radii.sm),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 13, color: c.t2),
                  const SizedBox(width: 7),
                  Text(
                    '${shortDayMonth(appointment.startAt)} · ${formatTimeOfDay(appointment.startAt)}',
                    style: AppType.caption.copyWith(
                        color: c.t1, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(
                      appointment.serviceName,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption.copyWith(color: c.t2),
                    ),
                  ),
                  Text(
                    formatCurrency(appointment.priceCents),
                    style: AppType.caption.copyWith(
                        color: c.t1, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            if (pending)
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: remarcou ? 'Aceitar' : 'Confirmar',
                      size: ButtonSize.small,
                      expand: true,
                      loading: _busy == AppointmentStatus.confirmed,
                      onPressed: _busy == null
                          ? () => _answer(AppointmentStatus.confirmed)
                          : null,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppButton(
                      label: remarcou ? 'Outro horário' : 'Remarcar',
                      variant: ButtonVariant.secondary,
                      size: ButtonSize.small,
                      expand: true,
                      onPressed: _busy == null
                          ? () => showRescheduleDialog(context, appointment)
                          : null,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: AppButton(
                      label: 'Recusar',
                      variant: ButtonVariant.danger,
                      size: ButtonSize.small,
                      expand: true,
                      loading: _busy == AppointmentStatus.cancelled,
                      onPressed: _busy == null
                          ? () => _answer(AppointmentStatus.cancelled)
                          : null,
                    ),
                  ),
                ],
              )
            else
              AppButton(
                label: 'Ver detalhes',
                variant: ButtonVariant.secondary,
                size: ButtonSize.small,
                expand: true,
                onPressed: () {
                  Navigator.of(context).maybePop();
                  showAppointmentDetail(context, appointment);
                },
              ),
          ],
        ],
      ),
    );
  }
}

Future<void> showRescheduleDialog(BuildContext context, Appointment appointment) =>
    showDialog<void>(
      context: context,
      builder: (_) => _RescheduleDialog(appointment: appointment),
    );

// Escolhe o dia e um horário livre do mesmo serviço. Ao salvar, a API grava o
// evento e o cliente recebe no WhatsApp o "de/para" com a opção de pedir outro.
class _RescheduleDialog extends StatefulWidget {
  final Appointment appointment;
  const _RescheduleDialog({required this.appointment});

  @override
  State<_RescheduleDialog> createState() => _RescheduleDialogState();
}

class _RescheduleDialogState extends State<_RescheduleDialog> {
  late DateTime _date;
  List<DateTime>? _slots;
  DateTime? _chosen;
  bool _saving = false;
  String? _error;

  Appointment get a => widget.appointment;

  @override
  void initState() {
    super.initState();
    _date = DateTime(a.startAt.year, a.startAt.month, a.startAt.day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _slots = null;
      _chosen = null;
    });
    final serviceId = a.serviceId;
    final slots = serviceId == null
        ? const <DateTime>[]
        : await AppScope.read(context)
            .freeSlots(_date, serviceId, employeeId: a.employeeId);
    if (!mounted) return;
    final now = DateTime.now();
    setState(() => _slots = slots.where((s) => s.isAfter(now)).toList());
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: DateTime(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 90)),
    );
    if (picked == null || !mounted) return;
    _date = picked;
    await _load();
  }

  Future<void> _save() async {
    final chosen = _chosen;
    if (chosen == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error =
        await AppScope.read(context).rescheduleAppointment(a.id, chosen);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      await _load();
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(
          'Remarcado para ${shortDayMonth(chosen)} às ${formatTimeOfDay(chosen)}. O cliente foi avisado no WhatsApp.'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final slots = _slots;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(Space.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: AppCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                title: 'Remarcar horário',
                subtitle:
                    '${a.customerName} · ${a.serviceName}. Está marcado para ${shortDayMonth(a.startAt)} às ${formatTimeOfDay(a.startAt)}. O cliente recebe o novo horário no WhatsApp.',
              ),
              AppButton(
                label: '${weekdayName(_date)}, ${shortDayMonth(_date)}',
                icon: Icons.calendar_today_outlined,
                variant: ButtonVariant.secondary,
                size: ButtonSize.small,
                onPressed: _saving ? null : _pickDate,
              ),
              const SizedBox(height: Space.md),
              if (slots == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: Space.lg),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (slots.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.md),
                  child: Text('Nenhum horário livre nesse dia. Escolha outro dia.',
                      style: AppType.small.copyWith(color: c.t2)),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.sm,
                      children: [
                        for (final s in slots)
                          ChoiceChip(
                            label: Text(formatTimeOfDay(s)),
                            selected: _chosen == s,
                            onSelected: _saving
                                ? null
                                : (_) => setState(() => _chosen = s),
                          ),
                      ],
                    ),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: Space.md),
                InfoBanner(tone: BannerTone.danger, message: _error!),
              ],
              const SizedBox(height: Space.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    label: 'Cancelar',
                    variant: ButtonVariant.ghost,
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: Space.sm),
                  AppButton(
                    label: 'Remarcar e avisar',
                    icon: Icons.check_rounded,
                    loading: _saving,
                    onPressed: _chosen == null ? null : _save,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}