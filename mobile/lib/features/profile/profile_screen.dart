import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/network/supabase_config.dart';
import '../../core/widgets/shared.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});
  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _busy = false;

  Future<void> _preferences(AccessibilityPreferences value) async {
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).setPreferences(value);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editAlias(CommunityUser user) async {
    var alias = user.displayAlias;
    var visible = user.rankingVisible;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Apelido público no ranking'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: alias,
                maxLength: 40,
                onChanged: (value) => alias = value,
                decoration: const InputDecoration(
                  labelText: 'Apelido público autorizado',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exibir apelido no ranking'),
                subtitle: const Text(
                  'Se desligado, sua posição continua privada e o ranking mostra um identificador anônimo.',
                ),
                value: visible,
                onChanged: (v) => setDialogState(() => visible = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).updateAlias(alias, visible);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          supabaseConfigured ? 'Sair da conta?' : 'Sair da demonstração?',
        ),
        content: Text(
          supabaseConfigured
              ? 'Sua conta e seus relatos continuarão salvos online.'
              : 'Os relatos e sua conta local continuarão salvos neste dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuar aqui'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sair da conta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).logout();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createAdminAccount() async {
    final name = TextEditingController();
    final email = TextEditingController();
    final password = TextEditingController();
    final key = GlobalKey<FormState>();
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Criar conta administrativa'),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) => requiredText(v, min: 2, max: 80),
              ),
              TextFormField(
                controller: email,
                decoration: const InputDecoration(labelText: 'E-mail'),
                keyboardType: TextInputType.emailAddress,
                validator: validateEmail,
              ),
              TextFormField(
                controller: password,
                decoration: const InputDecoration(labelText: 'Senha'),
                obscureText: true,
                validator: validatePassword,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Criar'),
          ),
        ],
      ),
    );
    if (created == true && mounted) {
      setState(() => _busy = true);
      try {
        await ref
            .read(appControllerProvider)
            .createAdminAccount(name.text, email.text, password.text);
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Conta administrativa criada.')),
          );
      } catch (e) {
        if (mounted) showError(context, e);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    name.dispose();
    email.dispose();
    password.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final user = app.user;
    if (user == null) return const SizedBox.shrink();
    final pendingPartner = app.isPartnerApplicationPending;
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil e configurações')),
      body: PageBody(
        children: [
          const SizedBox(height: 16),
          Align(
            child: ExcludeSemantics(
              child: Container(
                width: 76,
                height: 76,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFEBE3FF),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  user.name.characters.first.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: Brand.purple,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              user.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            pendingPartner
                ? '${user.email} · Empresa em análise'
                : '${user.email} · ${user.role.label}',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 13),
          ),
          const SectionTitle('Participação e privacidade'),
          Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  leading: const Icon(Icons.public, color: Brand.purple),
                  title: const Text('Rede atual'),
                  subtitle: Text(
                    user.organizationName,
                    style: const TextStyle(fontSize: 12, height: 1.7),
                  ),
                ),
                if (user.role != UserRole.admin && !pendingPartner)
                  const Divider(),
                if (user.role != UserRole.admin && !pendingPartner)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    leading: const Icon(
                      Icons.badge_outlined,
                      color: Brand.purple,
                    ),
                    title: const Text('Apelido público no ranking'),
                    subtitle: Text(
                      '${user.displayAlias} · ${user.rankingVisible ? 'Visível' : 'Anônimo'}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: _busy ? null : () => _editAlias(user),
                  ),
                if (!pendingPartner) ...[
                  const Divider(),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    leading: const Icon(
                      Icons.emoji_events_outlined,
                      color: Brand.purple,
                    ),
                    title: Text(
                      user.role == UserRole.admin
                          ? 'Consultar ranking da organização'
                          : 'Ranking e extrato de pontos',
                    ),
                    subtitle: Text(
                      user.role == UserRole.admin
                          ? 'Visualização do ranking, sem pontuação administrativa.'
                          : 'Saldo: ${app.wallet.availableBalance} pts · Ranking: ${app.wallet.earnedPoints} pts',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/ranking'),
                  ),
                ],
                if (user.role == UserRole.partner || app.myPartner != null) ...[
                  const Divider(),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    leading: const Icon(
                      Icons.storefront_outlined,
                      color: Brand.purple,
                    ),
                    title: Text(
                      pendingPartner
                          ? 'Acompanhar solicitação da empresa'
                          : 'Área da empresa parceira',
                    ),
                    subtitle: pendingPartner
                        ? Text(
                            '${app.myPartner!.companyName} · ${app.myPartner!.approvalStatus.label}',
                            style: const TextStyle(fontSize: 12),
                          )
                        : null,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/partner'),
                  ),
                ],
                if (user.role == UserRole.admin) ...[
                  const Divider(),
                  ListTile(
                    leading: const Icon(
                      Icons.person_add_alt_1,
                      color: Brand.purple,
                    ),
                    title: const Text('Criar conta de administrador'),
                    subtitle: const Text(
                      'Somente esta sessão administrativa pode iniciar esse cadastro.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _busy ? null : _createAdminAccount,
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    leading: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: Brand.purple,
                    ),
                    title: const Text('Moderação e administração'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/admin'),
                  ),
                ],
              ],
            ),
          ),
          const SectionTitle('Acessibilidade'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: const Text(
                    'Contraste reforçado',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Escurece textos secundários e realça contornos.',
                    style: TextStyle(fontSize: 12, height: 1.7),
                  ),
                  value: app.preferences.highContrast,
                  onChanged: _busy
                      ? null
                      : (value) => _preferences(
                          AccessibilityPreferences(
                            highContrast: value,
                            reduceMotion: app.preferences.reduceMotion,
                            largeText: app.preferences.largeText,
                          ),
                        ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: const Text(
                    'Reduzir movimento',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Desativa transições. Também respeitamos a preferência do sistema.',
                    style: TextStyle(fontSize: 12, height: 1.7),
                  ),
                  value: app.preferences.reduceMotion,
                  onChanged: _busy
                      ? null
                      : (value) => _preferences(
                          AccessibilityPreferences(
                            highContrast: app.preferences.highContrast,
                            reduceMotion: value,
                            largeText: app.preferences.largeText,
                          ),
                        ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: const EdgeInsets.all(16),
                  title: const Text(
                    'Texto ampliado no app',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Aumenta a escala mínima de leitura dentro do aplicativo.',
                    style: TextStyle(fontSize: 12, height: 1.7),
                  ),
                  value: app.preferences.largeText,
                  onChanged: _busy
                      ? null
                      : (value) => _preferences(
                          AccessibilityPreferences(
                            highContrast: app.preferences.highContrast,
                            reduceMotion: app.preferences.reduceMotion,
                            largeText: value,
                          ),
                        ),
                ),
              ],
            ),
          ),
          if (!kIsWeb) ...[
            const SizedBox(height: 16),
            Semantics(
              container: true,
              child: Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.accessibility_new,
                    color: Brand.purple,
                  ),
                  title: const Text('VLibras no aplicativo'),
                  subtitle: const Text(
                    'O Widget VLibras está disponível na versão Web. No aplicativo Android/iOS, essa integração ainda não está disponível. Enquanto isso, use TalkBack (Android) ou VoiceOver (iOS).',
                    style: TextStyle(fontSize: 12, height: 1.7),
                  ),
                ),
              ),
            ),
          ],
          const SectionTitle('Privacidade e projeto'),
          Card(
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  leading: const Icon(
                    Icons.privacy_tip_outlined,
                    color: Brand.purple,
                  ),
                  title: Text(
                    supabaseConfigured
                        ? 'Seus dados na comunidade'
                        : 'Seus dados nesta demonstração',
                    style: const TextStyle(fontSize: 14),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Você mantém o controle.'),
                      content: const SingleChildScrollView(
                        child: Text(
                          supabaseConfigured
                              ? 'Fotos e localizações exatas dos relatos ficam restritas a você e à moderação. O ranking público exibe apenas posição, apelido autorizado e pontuação ganha.'
                              : 'Os dados e resgates simulados são mantidos somente neste dispositivo, no armazenamento local do aplicativo.\n\nUse informações fictícias e evite fotografar pessoas ou dados pessoais.',
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Entendi'),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  leading: const Icon(Icons.info_outline, color: Brand.purple),
                  title: const Text(
                    'Sobre o Ponto Cego',
                    style: TextStyle(fontSize: 14),
                  ),
                  subtitle: Text(
                    supabaseConfigured
                        ? 'Mobile · versão MVP 0.2.0'
                        : 'Mobile · demonstração local 0.2.0',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'Ponto Cego',
                    applicationVersion: supabaseConfigured
                        ? '0.2.0'
                        : '0.2.0 · demonstração local',
                    applicationIcon: brandSymbol(size: 52),
                    children: const [
                      Text(
                        'Plataforma colaborativa para identificar barreiras de acessibilidade com localidades do OpenStreetMap, pontuação por contribuições validadas e troca por serviços de empresas parceiras.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          OutlinedButton.icon(
            onPressed: _busy ? null : _logout,
            icon: const Icon(Icons.logout),
            label: Text(_busy ? 'Aguarde…' : 'Sair da conta'),
          ),
          const SizedBox(height: 20),
          const DemoNotice(),
        ],
      ),
    );
  }
}
