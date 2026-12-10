import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/network/supabase_config.dart';
import '../../core/widgets/shared.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({
    super.key,
    this.register = false,
    this.partnerRegister = false,
  });
  final bool register;
  final bool partnerRegister;
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController(),
      _company = TextEditingController(),
      _document = TextEditingController(),
      _city = TextEditingController(),
      _contact = TextEditingController(),
      _accessibility = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true, _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _company.dispose();
    _document.dispose();
    _city.dispose();
    _contact.dispose();
    _accessibility.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_form.currentState!.validate()) {
      if (validatePassword(_password.text) != null) {
        _passwordFocus.requestFocus();
      }
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final app = ref.read(appControllerProvider);
      if (widget.register) {
        if (widget.partnerRegister) {
          await app.registerPartner(
            name: _name.text,
            email: _email.text,
            password: _password.text,
            companyName: _company.text,
            documentId: _document.text,
            city: _city.text,
            commercialContact: _contact.text,
            accessibilitySummary: _accessibility.text,
          );
          if (mounted && app.user == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Solicitação enviada. Confirme o e-mail para entrar.',
                ),
              ),
            );
            context.go('/login');
          }
        } else {
          await app.register(_name.text, _email.text, _password.text);
        }
      } else {
        await app.login(_email.text, _password.text);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = errorMessage(e));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _passwordFocus.requestFocus();
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fillDemo(String email) {
    _email.text = email;
    _password.text = demoPassword;
  }

  @override
  Widget build(BuildContext context) {
    final muted = mutedTextColor(context);
    return Scaffold(
      body: SafeArea(
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 510),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: AutofillGroup(
                  child: Form(
                    key: _form,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: BrandLogo(width: 182),
                        ),
                        const SizedBox(height: 32),
                        Semantics(
                          header: true,
                          child: Text(
                            widget.register
                                ? 'Um novo olhar\ncomeça com você.'
                                : 'Seu olhar pode\ntransformar espaços.',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.1,
                              height: 1.18,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          widget.register
                              ? widget.partnerRegister
                                    ? 'Envie a solicitação da empresa. O acesso às funções empresariais será liberado após a aprovação.'
                                    : supabaseConfigured
                                    ? 'Crie uma conta para registrar barreiras, somar pontos e trocar por serviços.'
                                    : 'Crie uma conta demonstrativa neste dispositivo.'
                              : 'Entre para registrar barreiras, acompanhar seu ranking e resgatar benefícios.',
                          style: TextStyle(color: muted, height: 1.7),
                        ),
                        const SizedBox(height: 22),
                        const DemoNotice(compact: true),
                        const SizedBox(height: 22),
                        if (_error != null) ErrorNotice(_error!),
                        if (widget.register) ...[
                          TextFormField(
                            controller: _name,
                            decoration: const InputDecoration(
                              labelText: 'Nome completo',
                              prefixIcon: Icon(Icons.person_outline),
                            ),
                            textInputAction: TextInputAction.next,
                            textCapitalization: TextCapitalization.words,
                            autofillHints: const [AutofillHints.name],
                            validator: (v) => requiredText(v, min: 2, max: 80),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (widget.partnerRegister) ...[
                          for (final item in <(TextEditingController, String)>[
                            (_company, 'Nome da empresa'),
                            (_document, 'CNPJ ou documento'),
                            (_city, 'Cidade'),
                            (_contact, 'Contato comercial'),
                            (
                              _accessibility,
                              'Recursos de acessibilidade oferecidos',
                            ),
                          ]) ...[
                            TextFormField(
                              controller: item.$1,
                              decoration: InputDecoration(labelText: item.$2),
                              validator: (v) =>
                                  requiredText(v, min: 2, max: 200),
                              textInputAction: TextInputAction.next,
                            ),
                            const SizedBox(height: 16),
                          ],
                        ],
                        TextFormField(
                          controller: _email,
                          decoration: const InputDecoration(
                            labelText: 'E-mail',
                            prefixIcon: Icon(Icons.alternate_email),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          validator: validateEmail,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _password,
                          focusNode: _passwordFocus,
                          decoration: InputDecoration(
                            labelText: 'Senha',
                            helperText: widget.register
                                ? '8 ou mais caracteres, com letras e números.'
                                : null,
                            helperMaxLines: 2,
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: _obscure
                                  ? 'Mostrar senha'
                                  : 'Ocultar senha',
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          obscureText: _obscure,
                          textInputAction: TextInputAction.done,
                          autofillHints: [
                            widget.register
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          validator: widget.register
                              ? validatePassword
                              : (v) => requiredText(v, max: 200),
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Text(
                            _busy
                                ? 'Aguarde…'
                                : widget.register
                                ? supabaseConfigured
                                      ? (widget.partnerRegister
                                            ? 'Enviar solicita��o de empresa'
                                            : 'Criar conta')
                                      : 'Criar conta local'
                                : 'Entrar',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => context.go(
                                  widget.register ? '/login' : '/register',
                                ),
                          child: Text(
                            widget.register
                                ? 'Já tenho uma conta'
                                : 'Criar uma conta',
                          ),
                        ),
                        if (!widget.register)
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => context.go('/register/partner'),
                            icon: const Icon(Icons.storefront_outlined),
                            label: const Text('Criar conta de empresa'),
                          ),
                        if (!widget.register && !supabaseConfigured) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _fillDemo(demoEmail),
                            icon: const Icon(Icons.science_outlined),
                            label: const Text(
                              'Preencher acesso de demonstração',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _fillDemo(demoPartnerEmail),
                                icon: const Icon(Icons.storefront_outlined),
                                label: const Text('Demo Parceiro'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _fillDemo(demoAdminEmail),
                                icon: const Icon(
                                  Icons.admin_panel_settings_outlined,
                                ),
                                label: const Text('Demo Moderação'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Contas locais (senha: PontoCego123!):\nComunidade: $demoEmail\nParceiro: $demoPartnerEmail\nAdmin: $demoAdminEmail',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: muted,
                              fontSize: 11,
                              height: 1.7,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Text(
                          supabaseConfigured
                              ? 'Use dados adequados. Relatos e fotos privadas ficam protegidos conforme as regras da plataforma.'
                              : 'Use dados fictícios. Esta conta é local e serve apenas para demonstração.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: muted,
                            height: 1.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
