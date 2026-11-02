import 'package:flutter/material.dart';

import '../../../../core/error/failures.dart';
import '../cubit/location_state.dart';

class LocationStatusBanner extends StatelessWidget {
  const LocationStatusBanner({
    required this.state,
    required this.onRetry,
    required this.onOpenSettings,
    super.key,
  });

  final LocationState state;
  final VoidCallback onRetry;
  final ValueChanged<Failure> onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final Failure? failure = state.failure;

    if (state.status == LocationStatus.loading) {
      return const _BannerCard(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Text('Đang xác định vị trí...'),
          ],
        ),
      );
    }

    if (state.status == LocationStatus.failure && failure != null) {
      final bool needsSettings =
          failure is LocationServiceDisabledFailure ||
          (failure is LocationPermissionFailure && failure.permanentlyDenied);

      return _BannerCard(
        child: Row(
          children: <Widget>[
            Icon(
              Icons.location_off_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(failure.message)),
            TextButton(
              onPressed: needsSettings
                  ? () => onOpenSettings(failure)
                  : onRetry,
              child: Text(needsSettings ? 'Mở cài đặt' : 'Thử lại'),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: child,
      ),
    );
  }
}
