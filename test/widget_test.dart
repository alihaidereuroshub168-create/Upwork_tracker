import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker_app_ui_only/app_routes.dart';
import 'package:tracker_app_ui_only/models/app_user.dart';
import 'package:tracker_app_ui_only/providers/providers.dart';
import 'package:tracker_app_ui_only/screens/role_selection_screen.dart';

void main() {
  testWidgets('shows the role selection screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: RoleSelectionScreen()),
    );

    expect(find.text('Tracker Management'), findsOneWidget);
    expect(find.text('Who is signing in?'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Employee'), findsOneWidget);
  });

  testWidgets('employee cannot open an admin route', (tester) async {
    final employee = AppUser(
      id: 'employee-id',
      name: 'Employee',
      email: 'employee@example.com',
      role: UserRole.employee,
      department: 'Operations',
      isActive: true,
      createdAt: DateTime(2026),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentAppUserProvider.overrideWith(
            (ref) => Stream.value(employee),
          ),
        ],
        child: MaterialApp(
          initialRoute: AppRoutes.adminDashboard,
          routes: AppRoutes.routes,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('This screen is not available for your account.'),
      findsOneWidget,
    );
    expect(find.text('Admin Dashboard'), findsNothing);
  });
}
