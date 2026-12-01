import 'dart:async';

import 'package:convexa/api/repositories.dart';
import 'package:convexa/models/models.dart';
import 'package:convexa/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSchedule extends Fake implements ScheduleRepository {
  final requests = <DateTime, Completer<List<Appointment>>>{};

  @override
  Future<List<Appointment>> byDate(DateTime date) =>
      (requests[date] = Completer<List<Appointment>>()).future;
}

class FakeShifts extends Fake implements ShiftRepository {
  @override
  Future<WorkShift> forDate(DateTime date) async => WorkShift.initial(date);
}

void main() {
  test('agenda keeps B when the request for A finishes last', () async {
    final schedule = FakeSchedule();
    final state = AppState(schedule: schedule, shifts: FakeShifts());
    addTearDown(state.dispose);
    final month = state.visibleMonth;
    final a = DateTime(month.year, month.month, 1);
    final b = DateTime(month.year, month.month, 2);
    Appointment appointment(DateTime date) => Appointment(
          id: '${date.day}',
          startAt: date,
          endAt: date.add(const Duration(minutes: 30)),
          customerName: '${date.day}',
          serviceName: 'Service',
          priceCents: 1000,
          durationMinutes: 30,
          status: AppointmentStatus.confirmed,
        );
    final loadA = state.selectDate(a);
    final loadB = state.selectDate(b);
    schedule.requests[b]!.complete([appointment(b)]);
    await loadB;
    expect(state.bookedAppointments.single.startAt, b);
    schedule.requests[a]!.complete([appointment(a)]);
    await loadA;
    expect(state.selectedDate, b);
    expect(state.bookedAppointments.single.startAt, b);
    expect(state.shift.date, b);
  });
}
