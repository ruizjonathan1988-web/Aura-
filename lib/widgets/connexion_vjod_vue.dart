import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../models/modeles.dart';
import '../services/config.dart';
import '../services/connexion_vjod.dart';
import '../services/etat.dart';
import '../services/sources.dart';
import '../theme/aura_theme.dart';
import 'aura_widgets.dart';

enum _Methode { quickConnect, identifiants, cle }

/// Se connecter à VJOD, dans les Réglages comme à l'accueil : un code Quick
/// Connect, l'identifiant et le mot de passe, ou (avec [avance]) une clé d'API.
class ConnexionVjodVue extends StatefulWidget {
  const ConnexionVjodVue({super.key, this.avance = true, this.autofocus = false, this.onBranche, this.encoreVoulue});
  final bool avance;
  final bool autofocus;

  /// La bibliothèque est branchée et répond.
  final VoidCallback? onBranche;

  /// Faux si le joueur a choisi autre chose pendant que le serveur répondait :
  /// la connexion est alors abandonnée. Sans réponse ici, elle va au bout,
  /// même si l'on a quitté l'écran.
  final bool Function()? encoreVoulue;

  @override
  State<ConnexionVjodVue> createState() => _ConnexionVjodVueState();
}

class _ConnexionVjodVueState extends State<ConnexionVjodVue> {
  final _adresse = TextEditingController();
  final _nom = TextEditingController();
  final _motDePasse = TextEditingController();
  final _utilisateurId = TextEditingController();
  final _cle = TextEditingController();
  bool _pret = false;
  _Methode _methode = _Methode.quickConnect;
  bool _enCours = false;
  String? _message;
  String? _code;

  /// Sur la télé, l'adresse déjà connue s'affiche ; on ne la tape que si on le demande.
  bool _changerAdresse = false;
  Timer? _attente;
  final _foyerAdresse = FocusNode(debugLabel: 'adresse du serveur');

  /// « Afficher mon code » puis « Nouveau code » : le même bouton, qui garde le focus.
  final _boutonCode = GlobalKey();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pret) return;
    _pret = true;
    final c = PorteeEtat.lire(context).connexion;
    _adresse.text = c.adresse.isNotEmpty ? c.adresse : Config.serveurVjod;
    _utilisateurId.text = c.utilisateurId;
    _cle.text = c.jeton;
    _changerAdresse = _adresse.text.isEmpty;
    if (!estTele(context)) _methode = _Methode.identifiants;
  }

  @override
  void dispose() {
    _attente?.cancel();
    _foyerAdresse.dispose();
    for (final c in [_adresse, _nom, _motDePasse, _utilisateurId, _cle]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Rien à remplir : le premier OK affiche le code.
  bool get _codePret => _methode == _Methode.quickConnect && !_changerAdresse;

  ConnexionVjod get _vjodClient => ConnexionVjod(adresse: _adresse.text, appareil: PorteeEtat.lire(context).appareil);

  Future<void> _brancher(ConnexionJellyfin c, EtatJeu etat, bool Function() voulue) async {
    try {
      final films = await SourceJellyfin(c).catalogue(emotion: Emotion.frissonner);
      if (!voulue()) return;
      await etat.reglerVjod(actif: true, c: c);
      etat.verifierSeances();
      _message = 'Bibliothèque VJOD branchée ! ${films.length} films à 3 étoiles ou plus rien que pour « Frissonner ».';
      if (mounted) widget.onBranche?.call();
    } on ErreurSource catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Connecté, mais la bibliothèque ne répond pas. Réessaie dans un instant.';
    }
  }

  Future<void> _seConnecter() async {
    final etat = PorteeEtat.lire(context);
    final voulue = widget.encoreVoulue ?? () => true;
    setState(() {
      _enCours = true;
      _message = null;
    });
    try {
      final c = switch (_methode) {
        _Methode.identifiants => await _vjodClient.avecIdentifiants(_nom.text, _motDePasse.text),
        _Methode.cle => ConnexionJellyfin(adresse: _adresse.text.trim(), utilisateurId: _utilisateurId.text.trim(), jeton: _cle.text.trim()),
        _Methode.quickConnect => throw StateError('Quick Connect passe par le code'),
      };
      await _brancher(c, etat, voulue);
    } on ErreurSource catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Le serveur ne répond pas à cette adresse. Vérifie-la (la même que dans VJOD).';
    }
    if (mounted) setState(() => _enCours = false);
  }

  Future<void> _demanderCode() async {
    if (_enCours) return;
    _attente?.cancel();
    setState(() {
      _enCours = true;
      _message = null;
      _code = null;
    });
    final client = _vjodClient;
    final etat = PorteeEtat.lire(context);
    final voulue = widget.encoreVoulue ?? () => true;
    try {
      final (secret, code) = await client.demanderCode();
      if (!mounted) return;
      setState(() => _code = code);
      var essais = 0;
      _attente = Timer.periodic(const Duration(seconds: 3), (t) async {
        if (!mounted) {
          t.cancel();
          return;
        }
        essais++;
        if (essais > 100) {
          t.cancel();
          if (mounted) setState(() => _message = 'Le code a expiré. Demandes-en un nouveau.');
          return;
        }
        final bool accepte;
        try {
          accepte = await client.codeAccepte(secret);
        } catch (_) {
          return; // On réessaie au prochain passage.
        }
        // Deux passages peuvent se croiser : un seul termine la connexion.
        if (!accepte || !t.isActive) return;
        t.cancel();
        try {
          await _brancher(await client.avecQuickConnect(secret), etat, voulue);
        } on ErreurSource catch (e) {
          _message = e.message;
        } catch (_) {
          _message = 'Code accepté, mais le serveur ne répond plus. Demande un nouveau code.';
        }
        if (mounted) setState(() => _code = null);
      });
    } on ErreurSource catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Le serveur ne répond pas à cette adresse. Vérifie-la (la même que dans VJOD).';
    }
    if (mounted) setState(() => _enCours = false);
  }

  @override
  Widget build(BuildContext context) {
    return Panneau(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('SE CONNECTER AVEC VJOD', style: AuraTexte.titre(16)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Pastille(libelle: 'Avec un code', choisie: _methode == _Methode.quickConnect, autofocus: widget.autofocus && !_codePret, onTap: () => setState(() => _methode = _Methode.quickConnect)),
          if (!estTele(context))
            Pastille(libelle: 'Identifiant et mot de passe', choisie: _methode == _Methode.identifiants, onTap: () => setState(() => _methode = _Methode.identifiants)),
          if (widget.avance)
            Pastille(libelle: 'Avancé', choisie: _methode == _Methode.cle, onTap: () => setState(() => _methode = _Methode.cle)),
        ]),
        const SizedBox(height: 14),
        Text('ADRESSE DU SERVEUR', style: AuraTexte.titre(14)),
        const SizedBox(height: 6),
        if (estTele(context) && !_changerAdresse)
          Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(_adresse.text, style: AuraTexte.corps(15)),
            Pastille(libelle: 'Changer', choisie: false, onTap: () {
              setState(() => _changerAdresse = true);
              WidgetsBinding.instance.addPostFrameCallback((_) => _foyerAdresse.requestFocus());
            }),
          ])
        else
          _champ(_adresse, 'La même que dans VJOD, par exemple https://…', foyer: _foyerAdresse),
        const SizedBox(height: 12),
        ...switch (_methode) {
          _Methode.quickConnect => _quickConnect(),
          _Methode.identifiants => [
              Text('TON IDENTIFIANT VJOD', style: AuraTexte.titre(14)),
              const SizedBox(height: 6),
              _champ(_nom, 'Ton nom d\'utilisateur'),
              const SizedBox(height: 10),
              Text('TON MOT DE PASSE', style: AuraTexte.titre(14)),
              const SizedBox(height: 6),
              _champ(_motDePasse, 'Ton mot de passe', secret: true),
              const SizedBox(height: 12),
              AuraBouton(libelle: _enCours ? 'Connexion…' : 'Me connecter', onPressed: _enCours ? null : _seConnecter),
            ],
          _Methode.cle => [
              Text('IDENTIFIANT UTILISATEUR JELLYFIN', style: AuraTexte.titre(14)),
              const SizedBox(height: 6),
              _champ(_utilisateurId, 'Dans l\'adresse de la page de ton profil Jellyfin'),
              const SizedBox(height: 10),
              Text('CLÉ D\'API', style: AuraTexte.titre(14)),
              const SizedBox(height: 6),
              _champ(_cle, 'Tableau de bord Jellyfin, Clés API, puis « + »', secret: true),
              const SizedBox(height: 12),
              AuraBouton(libelle: _enCours ? 'Vérification…' : 'Brancher', onPressed: _enCours ? null : _seConnecter),
            ],
        },
        if (_message != null) ...[
          const SizedBox(height: 12),
          Text(_message!, style: AuraTexte.corps(14, poids: FontWeight.w900)),
        ],
      ]),
    );
  }

  List<Widget> _quickConnect() => [
        if (_code == null) ...[
          Text(
            'Aura affiche un code. Sur un appareil déjà connecté à VJOD, ouvre le menu de ton avatar, « Connecter un appareil », et entre ce code. C\'est tout.',
            style: AuraTexte.corps(14),
          ),
          const SizedBox(height: 12),
          AuraBouton(key: _boutonCode, libelle: _enCours ? 'Demande en cours…' : 'Afficher mon code', autofocus: widget.autofocus && _codePret, onPressed: _demanderCode),
        ] else ...[
          Text('TON CODE', style: AuraTexte.titre(14)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            alignment: Alignment.center,
            decoration: AuraTrait.panneau(couleur: AuraCouleurs.jaune),
            child: Text(_code!, style: AuraTexte.titre(52).copyWith(letterSpacing: 10)),
          ),
          const SizedBox(height: 10),
          Text('Entre-le dans VJOD, sur un appareil déjà connecté : menu de ton avatar, « Connecter un appareil ». Aura se connecte dès que c\'est accepté.',
              style: AuraTexte.corps(14)),
          const SizedBox(height: 12),
          AuraBouton(key: _boutonCode, libelle: 'Nouveau code', principal: false, onPressed: _demanderCode),
        ],
      ];

  /// Le seul endroit où l'on tape sur la télé : l'adresse du serveur, et
  /// seulement si elle n'est pas déjà connue (exception à la règle R10).
  Widget _champ(TextEditingController c, String indication, {bool secret = false, FocusNode? foyer}) {
    final tele = estTele(context);
    final portee = FocusScope.of(context);
    final champ = TextField(
      controller: c,
      focusNode: foyer,
      obscureText: secret,
      style: AuraTexte.corps(15),
      onEditingComplete: tele ? portee.nextFocus : null,
      decoration: InputDecoration(
        hintText: indication,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(width: 2.5)),
      ),
    );
    if (!tele) return champ;
    // Un champ garde les flèches pour son curseur : à la télécommande, on n'en sortirait plus.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): portee.nextFocus,
        const SingleActivator(LogicalKeyboardKey.arrowUp): portee.previousFocus,
      },
      child: champ,
    );
  }
}
