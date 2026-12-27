import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import '../services/api_client.dart';
import '../services/crypto_service.dart';
import '../services/room_key_service.dart';
import '../services/token_storage.dart';
import '../theme/app_theme.dart';
import '../widgets/consent_dialog.dart';
import 'login_screen.dart';
import 'nearby_screen.dart';
import 'face_profile_screen.dart';
import 'room_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with TickerProviderStateMixin {
  int _selectedTab = 0;
  late final PageController _pageCtrl;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _onTabTap(int i) {
    setState(() => _selectedTab = i);
    _pageCtrl.animateToPage(i,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut);
  }

  Future<void> _logout() async {
    await TokenStorage.clearToken();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        pageBuilder: (_, a, b) => const LoginScreen(),
        transitionsBuilder: (_, a, b, child) =>
            FadeTransition(opacity: a, child: child),
        transitionDuration: const Duration(milliseconds: 400),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Intercept system back on HomeScreen to prevent going back to Login.
      // Double-tap back to exit is handled by returning canPop: false here
      // and showing a snackbar on first press instead.
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Press back again to exit'),
            duration: Duration(seconds: 2),
          ),
        );
      },
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppTheme.bgGradient),
          child: SafeArea(
            child: Column(
              children: [
                _buildTopBar(),
                Expanded(
                  child: PageView(
                    controller: _pageCtrl,
                    onPageChanged: (i) => setState(() => _selectedTab = i),
                    children: const [
                      _RoomsTab(),
                      NearbyScreen(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: _buildBottomNav(),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          // Logo
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: AppTheme.primaryGradient,
              borderRadius: AppTheme.radiusSm,
              boxShadow: AppTheme.primaryGlow,
            ),
            child: const Icon(Icons.face_retouching_natural_rounded,
                color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PICPING', style: AppTheme.heading.copyWith(color: AppTheme.primary)),
              Text('Your face. Your photos.',
                  style: AppTheme.bodySmall),
            ],
          ),
          const Spacer(),
          // Profile (face + name + email)
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              PageRouteBuilder(
                pageBuilder: (_, a, b) => const FaceProfileScreen(),
                transitionsBuilder: (_, a, b, child) =>
                    SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(1, 0),
                        end: Offset.zero,
                      ).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
                      child: child,
                    ),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppTheme.glassWhite,
                borderRadius: AppTheme.radiusSm,
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: const Icon(Icons.person_rounded,
                  color: AppTheme.textSecondary, size: 18),
            ),
          ),
          const SizedBox(width: 8),
          // Settings
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              PageRouteBuilder(
                pageBuilder: (_, a, b) => const SettingsScreen(),
                transitionsBuilder: (_, a, b, child) =>
                    SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(1, 0),
                        end: Offset.zero,
                      ).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
                      child: child,
                    ),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppTheme.glassWhite,
                borderRadius: AppTheme.radiusSm,
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: const Icon(Icons.settings_outlined,
                  color: AppTheme.textSecondary, size: 18),
            ),
          ),
          const SizedBox(width: 8),
          // Logout
          GestureDetector(
            onTap: _logout,
            child: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppTheme.glassWhite,
                borderRadius: AppTheme.radiusSm,
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: const Icon(Icons.logout_rounded,
                  color: AppTheme.textSecondary, size: 18),
            ),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(begin: -0.3);
  }

  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bgDark,
        border: const Border(top: BorderSide(color: AppTheme.glassBorder)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              _NavItem(
                icon: Icons.groups_rounded,
                label: 'Rooms',
                selected: _selectedTab == 0,
                onTap: () => _onTabTap(0),
              ),
              _NavItem(
                icon: Icons.wifi_tethering_rounded,
                label: 'Nearby',
                selected: _selectedTab == 1,
                onTap: () => _onTabTap(1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Nav Item ──────────────────────────────────────────────────────────────────
class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: selected ? AppTheme.primaryGradient : null,
            borderRadius: AppTheme.radiusMd,
            boxShadow: selected ? AppTheme.primaryGlow : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  color: selected ? Colors.white : AppTheme.textMuted,
                  size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                style: AppTheme.bodySmall.copyWith(
                  color: selected ? Colors.white : AppTheme.textMuted,
                  fontWeight:
                      selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Rooms Tab ─────────────────────────────────────────────────────────────────
class _RoomsTab extends StatefulWidget {
  const _RoomsTab();

  @override
  State<_RoomsTab> createState() => _RoomsTabState();
}

class _RoomsTabState extends State<_RoomsTab> {
  final _joinCodeCtrl    = TextEditingController();
  String _uploadPerm     = 'anyone';
  bool _loading          = false;
  String? _error;

  // ── Room history ────────────────────────────────────────────────
  List<dynamic> _myRooms  = [];
  bool _historyLoading    = false;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() => _historyLoading = true);
    try {
      final rooms = await ApiClient.getMyRooms();
      if (mounted) setState(() => _myRooms = rooms);
    } catch (_) {
      // History load failure is non-blocking — silently ignore.
    } finally {
      if (mounted) setState(() => _historyLoading = false);
    }
  }

  @override
  void dispose() {
    _joinCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _createRoom() async {
    setState(() { _loading = true; _error = null; });
    try {
      final room = await ApiClient.createRoom(null, _uploadPerm);
      if (!mounted) return;
      // Auto-generate and save room key immediately for seamless creator experience
      final key = CryptoService.generateRoomKey();
      await CryptoService.instance.saveRoomKey(room['id'].toString(), key);
      _loadHistory();
      _openRoom(room);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Could not create room: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinRoom() async {
    final input = _joinCodeCtrl.text.trim();
    // Full QR URI contains both room code + AES key
    if (RoomKeyService.instance.isJoinUri(input)) {
      await _joinByUri(input);
      return;
    }
    final code = input;
    if (code.length != 6) {
      setState(() => _error = 'Enter a valid 6-digit room code');
      return;
    }
    final consented = await showConsentDialog(context);
    if (!consented) return;
    setState(() { _loading = true; _error = null; });
    try {
      final room = await ApiClient.joinRoom(code, true);
      if (!mounted) return;
      _loadHistory();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Joined room. Scan the QR code or paste the invite link to unlock photos.'),
        ),
      );
      _openRoom(room);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Could not join room: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinByUri(String uriString) async {
    final parsed = RoomKeyService.instance.parseJoinUri(uriString);
    if (parsed == null) { setState(() => _error = 'Invalid QR code'); return; }
    final consented = await showConsentDialog(context);
    if (!consented) return;
    setState(() { _loading = true; _error = null; });
    try {
      final room = await ApiClient.joinRoom(parsed.roomCode, true);
      if (!mounted) return;
      await CryptoService.instance.saveRoomKey(room['id'].toString(), parsed.key);
      _loadHistory();
      _openRoom(room);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Could not join: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scanQrToJoin() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => const _HomeQrScanDialog(),
    );
    if (result == null || !mounted) return;
    setState(() => _joinCodeCtrl.text = result);
    await _joinRoom();
  }

  void _openRoom(Map<String, dynamic> room) {
    Navigator.of(context).push(PageRouteBuilder(
      pageBuilder: (_, a, b) => RoomScreen(room: room),
      transitionsBuilder: (_, a, b, child) => SlideTransition(
        position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOut)),
        child: child,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeroBanner(),
          const SizedBox(height: 24),
          _buildCreateCard(),
          const SizedBox(height: 16),
          _buildJoinCard(),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _buildErrorBanner(),
          ],
          const SizedBox(height: 24),
          _buildHistorySection(),
        ],
      ),
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.primary.withOpacity(0.25),
            AppTheme.secondary.withOpacity(0.1),
          ],
        ),
        borderRadius: AppTheme.radiusLg,
        border: Border.all(color: AppTheme.primary.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Find Your Photos', style: AppTheme.heading),
                const SizedBox(height: 6),
                Text(
                  'Create a room for your event or join one to instantly '
                  'find all photos you appear in.',
                  style: AppTheme.body,
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.15),
              borderRadius: AppTheme.radiusMd,
            ),
            child: const Icon(Icons.image_search_rounded,
                color: AppTheme.primaryLight, size: 36),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 50.ms).slideY(begin: 0.2);
  }

  Widget _buildCreateCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.glassWhite,
        borderRadius: AppTheme.radiusLg,
        border: Border.all(color: AppTheme.glassBorder),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: AppTheme.radiusSm,
                ),
                child: const Icon(Icons.add_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Text('Create a Room', style: AppTheme.heading),
            ],
          ),
          const SizedBox(height: 20),

          Text('Who can upload photos?', style: AppTheme.label),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _uploadPerm = 'anyone'),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _uploadPerm == 'anyone'
                          ? AppTheme.primary.withOpacity(0.15)
                          : Colors.transparent,
                      borderRadius: AppTheme.radiusMd,
                      border: Border.all(
                        color: _uploadPerm == 'anyone'
                            ? AppTheme.primary
                            : AppTheme.glassBorder,
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.people_rounded,
                            color: _uploadPerm == 'anyone'
                                ? AppTheme.primary
                                : AppTheme.textMuted,
                            size: 20),
                        const SizedBox(height: 6),
                        Text('Anyone',
                            style: AppTheme.label.copyWith(
                              color: _uploadPerm == 'anyone'
                                  ? AppTheme.textPrimary
                                  : AppTheme.textMuted,
                            )),
                        Text('All members can upload',
                            style: AppTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () =>
                      setState(() => _uploadPerm = 'creator_only'),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _uploadPerm == 'creator_only'
                          ? AppTheme.primary.withOpacity(0.15)
                          : Colors.transparent,
                      borderRadius: AppTheme.radiusMd,
                      border: Border.all(
                        color: _uploadPerm == 'creator_only'
                            ? AppTheme.primary
                            : AppTheme.glassBorder,
                        width: 1.5,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            color: _uploadPerm == 'creator_only'
                                ? AppTheme.primary
                                : AppTheme.textMuted,
                            size: 20),
                        const SizedBox(height: 6),
                        Text('Only Me',
                            style: AppTheme.label.copyWith(
                              color: _uploadPerm == 'creator_only'
                                  ? AppTheme.textPrimary
                                  : AppTheme.textMuted,
                            )),
                        Text('Creator uploads only',
                            style: AppTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          GestureDetector(
            onTap: _loading ? null : _createRoom,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 52,
              decoration: BoxDecoration(
                gradient: _loading ? null : AppTheme.primaryGradient,
                color: _loading ? AppTheme.glassWhite : null,
                borderRadius: AppTheme.radiusMd,
                boxShadow: _loading ? null : AppTheme.primaryGlow,
              ),
              child: Center(
                child: _loading
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation(Colors.white)),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_circle_outline_rounded,
                              color: Colors.white, size: 18),
                          const SizedBox(width: 10),
                          Text('Create Room', style: AppTheme.buttonText),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 150.ms).slideY(begin: 0.3);
  }

  Widget _buildJoinCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.glassWhite,
        borderRadius: AppTheme.radiusLg,
        border: Border.all(color: AppTheme.glassBorder),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppTheme.cyanGradient,
                  borderRadius: AppTheme.radiusSm,
                  boxShadow: AppTheme.cyanGlow,
                ),
                child: const Icon(Icons.login_rounded,
                    color: Colors.white, size: 18),
              ),
              const SizedBox(width: 12),
              Text('Join a Room', style: AppTheme.heading),
            ],
          ),
          const SizedBox(height: 20),

          TextField(
            controller: _joinCodeCtrl,
            style: AppTheme.displayMd.copyWith(
              letterSpacing: 8,
              color: AppTheme.primaryLight,
            ),
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              labelText: '6-digit room code',
              counterText: '',
              prefixIcon: const Icon(Icons.tag_rounded,
                  color: AppTheme.textMuted, size: 20),
              suffixIcon: _joinCodeCtrl.text.length == 6
                  ? const Icon(Icons.check_circle_rounded,
                      color: AppTheme.success, size: 20)
                  : IconButton(
                      tooltip: 'Scan Room QR',
                      onPressed: _scanQrToJoin,
                      icon: const Icon(Icons.qr_code_scanner_rounded,
                          color: AppTheme.primary, size: 20),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),

          GestureDetector(
            onTap: _loading ? null : _joinRoom,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 52,
              decoration: BoxDecoration(
                gradient: _loading ? null : AppTheme.cyanGradient,
                color: _loading ? AppTheme.glassWhite : null,
                borderRadius: AppTheme.radiusMd,
                boxShadow: _loading ? null : AppTheme.cyanGlow,
              ),
              child: Center(
                child: _loading
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation(Colors.white)),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.meeting_room_rounded,
                              color: Colors.white, size: 18),
                          const SizedBox(width: 10),
                          Text('Join Room', style: AppTheme.buttonText),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 250.ms).slideY(begin: 0.3);
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.error.withOpacity(0.1),
        borderRadius: AppTheme.radiusSm,
        border: Border.all(color: AppTheme.error.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: AppTheme.error, size: 16),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_error!,
                  style: AppTheme.body.copyWith(color: AppTheme.error))),
        ],
      ),
    ).animate().shake();
  }

  Widget _buildHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.12),
                borderRadius: AppTheme.radiusSm,
              ),
              child: const Icon(Icons.history_rounded,
                  color: AppTheme.primaryLight, size: 16),
            ),
            const SizedBox(width: 10),
            Text('Room History', style: AppTheme.heading),
            const Spacer(),
            if (_historyLoading)
              const SizedBox(
                  width: 14, height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(AppTheme.primary))),
          ],
        ),
        const SizedBox(height: 12),
        if (!_historyLoading && _myRooms.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.glassWhite,
              borderRadius: AppTheme.radiusLg,
              border: Border.all(color: AppTheme.glassBorder),
            ),
            child: Column(
              children: [
                Icon(Icons.meeting_room_outlined,
                    color: AppTheme.textMuted, size: 32),
                const SizedBox(height: 8),
                Text('No rooms yet',
                    style: AppTheme.label.copyWith(color: AppTheme.textMuted)),
                const SizedBox(height: 4),
                Text('Create or join a room to see it here',
                    style: AppTheme.bodySmall, textAlign: TextAlign.center),
              ],
            ),
          ).animate().fadeIn(delay: 350.ms)
        else
          ...List.generate(_myRooms.length, (i) {
            final room = _myRooms[i] as Map<String, dynamic>;
            final bool isCreator = room['is_creator'] as bool? ?? false;
            final String code = room['code'] as String? ?? '------';
            final String? name = room['name'] as String?;
            final String joinedAt = _formatDate(room['joined_at'] as String?);

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: AppTheme.glassWhite,
                borderRadius: AppTheme.radiusLg,
                border: Border.all(color: AppTheme.glassBorder),
                boxShadow: AppTheme.cardShadow,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: AppTheme.radiusLg,
                child: InkWell(
                  borderRadius: AppTheme.radiusLg,
                  onTap: () {
                    // Re-open the room directly from history
                    Navigator.of(context).push(
                      PageRouteBuilder(
                        pageBuilder: (_, a, b) => RoomScreen(room: room),
                        transitionsBuilder: (_, a, b, child) =>
                            SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(1, 0),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                  parent: a, curve: Curves.easeOut)),
                              child: child,
                            ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: isCreator
                                ? AppTheme.primaryGradient
                                : AppTheme.cyanGradient,
                            borderRadius: AppTheme.radiusSm,
                          ),
                          child: Icon(
                            isCreator
                                ? Icons.star_rounded
                                : Icons.person_rounded,
                            color: Colors.white, size: 16,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    name?.isNotEmpty == true
                                        ? name!
                                        : 'Room #$code',
                                    style: AppTheme.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: (isCreator
                                              ? AppTheme.primary
                                              : AppTheme.secondary)
                                          .withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      isCreator ? 'Creator' : 'Member',
                                      style: AppTheme.bodySmall.copyWith(
                                        color: isCreator
                                            ? AppTheme.primaryLight
                                            : AppTheme.secondary,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Code: $code  ·  $joinedAt',
                                style: AppTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded,
                            color: AppTheme.textMuted, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ).animate().fadeIn(delay: Duration(milliseconds: 350 + i * 60))
                .slideY(begin: 0.2);
          }),
      ],
    );
  }

  String _formatDate(String? isoString) {
    if (isoString == null) return '';
    try {
      final dt = DateTime.parse(isoString).toLocal();
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return '';
    }
  }
}

// ── QR Scan dialog for joining rooms ─────────────────────────────────────────

class _HomeQrScanDialog extends StatelessWidget {
  const _HomeQrScanDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppTheme.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Row(
              children: [
                Text('Scan Room QR', style: AppTheme.heading),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 280,
            child: ClipRRect(
              borderRadius: AppTheme.radiusMd,
              child: MobileScanner(
                onDetect: (capture) {
                  final value = capture.barcodes.firstOrNull?.rawValue;
                  if (value != null && value.isNotEmpty) {
                    Navigator.pop(context, value);
                  }
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Scan the creator\'s Room Key QR to join with photo access',
              style: AppTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
