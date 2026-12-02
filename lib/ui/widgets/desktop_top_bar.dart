import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../providers/library_provider.dart';
import '../../providers/profile_provider.dart';
import 'dynamics_logo.dart';

/// Spotify Desktop global top bar with history navigation, Home button,
/// pill Search input, and top-right Profile avatar control.
class DesktopTopBar extends StatefulWidget {
  final bool canGoBack;
  final bool canGoForward;
  final bool isHomeActive;
  final bool isProfileActive;
  final FocusNode searchFocusNode;
  final TextEditingController searchController;
  final VoidCallback onGoBack;
  final VoidCallback onGoForward;
  final VoidCallback onOpenHome;
  final VoidCallback onOpenProfile;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;

  const DesktopTopBar({
    super.key,
    required this.canGoBack,
    required this.canGoForward,
    required this.isHomeActive,
    required this.isProfileActive,
    required this.searchFocusNode,
    required this.searchController,
    required this.onGoBack,
    required this.onGoForward,
    required this.onOpenHome,
    required this.onOpenProfile,
    required this.onSearchChanged,
    required this.onClearSearch,
  });

  @override
  State<DesktopTopBar> createState() => _DesktopTopBarState();
}

class _DesktopTopBarState extends State<DesktopTopBar> {
  bool _isSearchFocused = false;

  @override
  void initState() {
    super.initState();
    widget.searchFocusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant DesktopTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchFocusNode != widget.searchFocusNode) {
      oldWidget.searchFocusNode.removeListener(_onFocusChange);
      widget.searchFocusNode.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    widget.searchFocusNode.removeListener(_onFocusChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) {
      setState(() => _isSearchFocused = widget.searchFocusNode.hasFocus);
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'D';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void _showShortcutsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DynamicsTheme.darkSurface,
        shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
        title: const Text(
          'Desktop Keyboard Shortcuts',
          style: TextStyle(color: DynamicsTheme.textBase, fontWeight: FontWeight.w700),
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ShortcutRow(keys: 'Space', description: 'Play / Pause track'),
            _ShortcutRow(keys: 'Ctrl + F', description: 'Focus global search'),
            _ShortcutRow(keys: 'Alt + Left / Right', description: 'Previous / Next track'),
            _ShortcutRow(keys: 'Ctrl + Up / Down', description: 'Adjust volume'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close', style: TextStyle(color: DynamicsTheme.spotifyGreen)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    final profile = context.watch<ProfileProvider>();
    final avatarPath = profile.avatarPath;
    final hasAvatar = avatarPath != null && File(avatarPath).existsSync();

    return Container(
      height: 58,
      color: Colors.black,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          // Left: Overflow actions + Workspace History (< >)
          PopupMenuButton<String>(
            tooltip: 'Dynamics menu',
            icon: const Icon(Icons.more_horiz_rounded, color: DynamicsTheme.textMuted, size: 22),
            color: DynamicsTheme.darkSurface,
            shape: RoundedRectangleBorder(borderRadius: DynamicsTheme.radiusCard),
            onSelected: (value) async {
              if (value == 'sync' && !library.isCloudSyncing) {
                final added = await library.syncCloudLibrary(silent: false);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      backgroundColor: DynamicsTheme.darkSurface,
                      behavior: SnackBarBehavior.floating,
                      content: Text(
                        library.cloudSyncError ??
                            (added > 0
                                ? 'Synced $added new songs from Dynamics Cloud!'
                                : 'Cloud library up to date (${library.cloudTracksCount} tracks)'),
                        style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                      ),
                    ),
                  );
              } else if (value == 'download_all' && !library.isBatchDownloading) {
                await library.downloadAllCloudSongs();
              } else if (value == 'shortcuts') {
                _showShortcutsDialog(context);
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'sync',
                enabled: !library.isCloudSyncing,
                child: const Row(
                  children: [
                    Icon(Icons.cloud_sync_rounded, color: DynamicsTheme.spotifyGreen, size: 18),
                    SizedBox(width: 10),
                    Text('Sync Cloud Library', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                  ],
                ),
              ),
              if (library.streamOnlyCount > 0)
                PopupMenuItem(
                  value: 'download_all',
                  enabled: !library.isBatchDownloading,
                  child: Row(
                    children: [
                      const Icon(Icons.download_for_offline_outlined, color: DynamicsTheme.textBase, size: 18),
                      const SizedBox(width: 10),
                      Text(
                        'Download All Offline (${library.streamOnlyCount})',
                        style: const TextStyle(color: DynamicsTheme.textBase, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'shortcuts',
                child: Row(
                  children: [
                    Icon(Icons.keyboard_rounded, color: DynamicsTheme.textMuted, size: 18),
                    SizedBox(width: 10),
                    Text('Keyboard shortcuts', style: TextStyle(color: DynamicsTheme.textBase, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Go back',
            icon: const Icon(Icons.chevron_left_rounded, size: 26),
            color: widget.canGoBack ? DynamicsTheme.textBase : DynamicsTheme.borderGray,
            splashRadius: 18,
            onPressed: widget.canGoBack ? widget.onGoBack : null,
          ),
          IconButton(
            tooltip: 'Go forward',
            icon: const Icon(Icons.chevron_right_rounded, size: 26),
            color: widget.canGoForward ? DynamicsTheme.textBase : DynamicsTheme.borderGray,
            splashRadius: 18,
            onPressed: widget.canGoForward ? widget.onGoForward : null,
          ),
          const SizedBox(width: 8),
          const DynamicsLogo(fontSize: 18),

          // Center: Circular Home button + Global Pill Search Input
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Tooltip(
                      message: 'Home',
                      child: Material(
                        color: widget.isHomeActive
                            ? DynamicsTheme.darkCard
                            : DynamicsTheme.midDark,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.onOpenHome,
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: Icon(
                              widget.isHomeActive
                                  ? Icons.home_filled
                                  : Icons.home_outlined,
                              color: widget.isHomeActive
                                  ? DynamicsTheme.textBase
                                  : DynamicsTheme.textMuted,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 140),
                        height: 42,
                        decoration: BoxDecoration(
                          color: DynamicsTheme.midDark,
                          borderRadius: DynamicsTheme.radiusPill,
                          border: Border.all(
                            color: _isSearchFocused
                                ? DynamicsTheme.textBase
                                : DynamicsTheme.darkCard,
                            width: _isSearchFocused ? 1.5 : 1.0,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.search_rounded,
                              color: _isSearchFocused
                                  ? DynamicsTheme.textBase
                                  : DynamicsTheme.textMuted,
                              size: 21,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: widget.searchController,
                                focusNode: widget.searchFocusNode,
                                style: const TextStyle(
                                  color: DynamicsTheme.textBase,
                                  fontSize: 14,
                                ),
                                cursorColor: DynamicsTheme.spotifyGreen,
                                decoration: const InputDecoration(
                                  hintText: 'What do you want to play?',
                                  hintStyle: TextStyle(
                                    color: DynamicsTheme.textMuted,
                                    fontSize: 14,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onChanged: widget.onSearchChanged,
                              ),
                            ),
                            if (widget.searchController.text.isNotEmpty)
                              Tooltip(
                                message: 'Clear search',
                                child: InkWell(
                                  borderRadius: DynamicsTheme.radiusFullPill,
                                  onTap: widget.onClearSearch,
                                  child: const Padding(
                                    padding: EdgeInsets.all(4.0),
                                    child: Icon(
                                      Icons.close_rounded,
                                      color: DynamicsTheme.textMuted,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Right: Cloud Sync Indicator + Profile Avatar Pill
          if (library.isCloudSyncing)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Tooltip(
                message: 'Syncing Dynamics Cloud',
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(DynamicsTheme.spotifyGreen),
                  ),
                ),
              ),
            ),
          Tooltip(
            message: '${profile.displayName} (Profile & Wrapped)',
            child: Material(
              color: DynamicsTheme.midDark,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onOpenProfile,
                child: Container(
                  width: 38,
                  height: 38,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: widget.isProfileActive
                          ? DynamicsTheme.spotifyGreen
                          : DynamicsTheme.borderGray,
                      width: widget.isProfileActive ? 2 : 1,
                    ),
                  ),
                  child: CircleAvatar(
                    backgroundColor: const Color(0xFF282828),
                    backgroundImage: hasAvatar ? FileImage(File(avatarPath)) : null,
                    child: !hasAvatar
                        ? Text(
                            _initials(profile.displayName),
                            style: const TextStyle(
                              color: DynamicsTheme.textBase,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  final String keys;
  final String description;

  const _ShortcutRow({required this.keys, required this.description});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: DynamicsTheme.midDark,
              borderRadius: DynamicsTheme.radiusSmall,
              border: Border.all(color: DynamicsTheme.borderGray),
            ),
            child: Text(
              keys,
              style: const TextStyle(
                color: DynamicsTheme.textBase,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              description,
              style: const TextStyle(color: DynamicsTheme.textMuted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
