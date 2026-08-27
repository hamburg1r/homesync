import 'dart:io';

import 'package:flutter/material.dart';
import 'package:homesync_mobile/features/catalog/data/sync/background_ingest_runner.dart';
import 'package:homesync_mobile/features/settings/data/settings_store.dart';

/// Android background sync + battery optimization controls.
class SettingsBackgroundSection extends StatefulWidget {
  const SettingsBackgroundSection({
    super.key,
    required this.settings,
    required this.backgroundIngest,
    this.onPolicyChanged,
  });

  final SettingsStore settings;
  final BackgroundIngestRunner backgroundIngest;
  final Future<void> Function({required bool promptBattery})? onPolicyChanged;

  @override
  State<SettingsBackgroundSection> createState() =>
      _SettingsBackgroundSectionState();
}

class _SettingsBackgroundSectionState extends State<SettingsBackgroundSection>
    with WidgetsBindingObserver {
  bool? _batteryExempt;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshBatteryStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshBatteryStatus();
    }
  }

  Future<void> _refreshBatteryStatus() async {
    if (!Platform.isAndroid) return;
    final exempt = await widget.backgroundIngest.isBatteryOptimizationIgnored();
    if (!mounted) return;
    setState(() => _batteryExempt = exempt);
  }

  Future<void> _applyPolicy({bool promptBattery = false}) async {
    final fn = widget.onPolicyChanged;
    if (fn != null) {
      await fn(promptBattery: promptBattery);
    }
  }

  Future<void> _toggleAlwaysOn(bool value) async {
    setState(() => _busy = true);
    try {
      await widget.settings.setBackgroundAlwaysOn(value);
      await _applyPolicy(promptBattery: value);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openBatterySettings() async {
    setState(() => _busy = true);
    try {
      final opened =
          await widget.backgroundIngest.openBatteryOptimizationSettings();
      if (!mounted) return;
      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open battery settings on this device'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestExemption() async {
    setState(() => _busy = true);
    try {
      await widget.backgroundIngest.requestBatteryOptimizationExemption();
      await _refreshBatteryStatus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!Platform.isAndroid) {
      return const SizedBox.shrink();
    }

    final syncOn = widget.settings.syncEnabled;
    final alwaysOn = widget.settings.backgroundAlwaysOn;
    final exempt = _batteryExempt;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Background sync', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Run in background (24/7)'),
          subtitle: const Text(
            'Keeps a persistent notification and uploads while the app is '
            'closed — like Syncthing.',
          ),
          value: syncOn && alwaysOn,
          onChanged: !syncOn || _busy
              ? null
              : (value) => _toggleAlwaysOn(value),
        ),
        if (!syncOn)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Turn on Sync with PC above to enable background uploads.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            exempt == true ? Icons.battery_full : Icons.battery_alert,
            color: exempt == true
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.error,
          ),
          title: const Text('Battery optimization'),
          subtitle: Text(
            exempt == null
                ? 'Checking…'
                : exempt
                    ? 'Not optimized — background uploads allowed'
                    : 'Optimized — Android may stop uploads in background',
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: _busy ? null : _openBatterySettings,
              child: const Text('Open battery settings'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : _requestExemption,
              child: const Text('Request exemption'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Realme / ColorOS tips'),
          subtitle: const Text('Required on many Realme phones'),
          children: const [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('1. Battery optimization'),
              subtitle: Text(
                'Tap Open battery settings above → Homesync → Don\'t optimize.',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('2. Auto-start'),
              subtitle: Text(
                'Settings → App Management → Homesync → Auto-start → On.',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('3. Background activity'),
              subtitle: Text(
                'Settings → Battery → App battery management → Homesync → '
                'Allow background activity.',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('4. Lock in recents'),
              subtitle: Text(
                'Recent apps → Homesync → lock icon so the system won\'t '
                'swipe it away.',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
