import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../services/etat.dart';
import '../services/historique.dart';
import '../services/mise_a_jour.dart';
import '../theme/aura_theme.dart';
import '../widgets/aura_widgets.dart';
import '../widgets/connexion_vjod_vue.dart';
import '../widgets/fenetre_mise_a_jour.dart';

/// Réglages : jouer avec la sélection de démonstration, ou brancher sa
/// bibliothèque VJOD. Trois façons de se connecter, de la plus simple à la
/// plus technique : un code Quick Connect, l'identifiant et le mot de passe
/// VJOD, ou (avancé) l'identifiant Jellyfin et une clé d'API.
class ReglagesEcran extends StatefulWidget {
  const ReglagesEcran({super.key});

  @override
  State<ReglagesEcran> createState() => _ReglagesEcranState();
}

class _ReglagesEcranState extends State<ReglagesEcran> {
  bool _pret = false;
  bool _vjod = false;
  String? _messageMaj;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pret) return;
    _pret = true;
    final etat = PorteeEtat.lire(context);
    _vjod = etat.mode == ModeJeu.vjod;
  }

  Future<void> _demo() async {
    final etat = PorteeEtat.lire(context);
    // Tout de suite : une connexion encore en cours est abandonnée.
    setState(() => _vjod = false);
    await etat.reglerVjod(actif: false, c: etat.connexion);
  }

  Future<void> _chercherMiseAJour() async {
    setState(() => _messageMaj = 'Je regarde s\'il y a une nouvelle version…');
    final v = await MiseAJour.verifier(forcer: true);
    if (!mounted) return;
    setState(() => _messageMaj = v == null ? 'Aura est à jour (ou GitHub ne répond pas).' : null);
    if (v != null) await proposerMiseAJour(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final etat = PorteeEtat.of(context);
    final branche = etat.mode == ModeJeu.vjod && etat.connexion.complete;
    return Scaffold(
      body: FondTrame(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const EnTeteRetour(titre: 'Réglages'),
                    const SizedBox(height: 18),
                    Panneau(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('OÙ LE JEU CHOISIT TES FILMS', style: AuraTexte.titre(16)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Pastille(libelle: 'Sélection Aura', choisie: !_vjod, onTap: _demo),
                          Pastille(libelle: 'Ma bibliothèque VJOD', choisie: _vjod, autofocus: true, onTap: () => setState(() => _vjod = true)),
                        ]),
                        const SizedBox(height: 10),
                        Text(
                          _vjod
                              ? 'Les cartes viennent de ta bibliothèque VJOD, et « Lancer dans VJOD » ouvre le film directement, sur la télé comme sur le téléphone. Les films que tu termines sont validés automatiquement.'
                              : 'Une sélection de 73 films reconnus, pour découvrir le jeu sans serveur.',
                          style: AuraTexte.corps(13, couleur: AuraCouleurs.texteDoux),
                        ),
                        if (branche) ...[
                          const SizedBox(height: 10),
                          Text('Connecté à ${etat.connexion.adresse}', style: AuraTexte.corps(13, poids: FontWeight.w900)),
                        ],
                      ]),
                    ),
                    if (_vjod) ...[const SizedBox(height: 16), ConnexionVjodVue(encoreVoulue: () => _vjod)],
                    const SizedBox(height: 16),
                    Panneau(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('LES RÈGLES DU JEU', style: AuraTexte.titre(16)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Pastille(libelle: 'Au fil des séances', choisie: !etat.toutOuvert, onTap: () => etat.changerToutOuvert(false)),
                          Pastille(libelle: 'Je connais déjà le jeu : tout ouvrir', choisie: etat.toutOuvert, onTap: () => etat.changerToutOuvert(true)),
                        ]),
                        const SizedBox(height: 10),
                        Text('Au fil des séances, Pop présente une règle à la fois : le deck à la 2e séance, les niveaux à la 3e, le Festival à la 4e, les pouvoirs à la 5e, le Casse à la 6e, les coups de théâtre à la 7e, les crasses à la 9e.',
                            style: AuraTexte.corps(13, couleur: AuraCouleurs.texteDoux)),
                        const SizedBox(height: 14),
                        Text('NOUVELLES DES AMIS', style: AuraTexte.titre(16)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Pastille(libelle: 'Oui, préviens-moi', choisie: etat.avisAmis, onTap: () => etat.changerAvisAmis(true)),
                          Pastille(libelle: 'Non merci', choisie: !etat.avisAmis, onTap: () => etat.changerAvisAmis(false)),
                        ]),
                        const SizedBox(height: 6),
                        Text('Quand un ami te propose un film, t\'offre un cadeau ou te fait une crasse, même appli fermée (vérifié environ toutes les heures).',
                            style: AuraTexte.corps(13, couleur: AuraCouleurs.texteDoux)),
                        const SizedBox(height: 14),
                        Text('LE TON DE POP', style: AuraTexte.titre(16)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Pastille(libelle: 'Insolent', choisie: etat.popInsolent, onTap: () => etat.changerTonDePop(true)),
                          Pastille(libelle: 'Gentil', choisie: !etat.popInsolent, onTap: () => etat.changerTonDePop(false)),
                        ]),
                        const SizedBox(height: 14),
                        Text('LES SONS', style: AuraTexte.titre(16)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Pastille(libelle: 'Avec le son', choisie: etat.sonsActifs, onTap: () => etat.changerSons(true)),
                          Pastille(libelle: 'En silence', choisie: !etat.sonsActifs, onTap: () => etat.changerSons(false)),
                        ]),
                        const SizedBox(height: 14),
                        Text('NOUVELLES DU JEU', style: AuraTexte.titre(16)),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          Pastille(libelle: 'Oui, deux par semaine au plus', choisie: etat.avisActifs, onTap: () => etat.changerAvis(true)),
                          Pastille(libelle: 'Non merci', choisie: !etat.avisActifs, onTap: () => etat.changerAvis(false)),
                        ]),
                        const SizedBox(height: 10),
                        Text('Le lundi, ta charge de pouvoir revenue ; le jour où un rival te fait une crasse. Jamais le même jour que le rappel « Alors, ce film ? ».',
                            style: AuraTexte.corps(13, couleur: AuraCouleurs.texteDoux)),
                      ]),
                    ),
                    const SizedBox(height: 16),
                    const _Historique(),
                    if (MiseAJour.possible) ...[
                      const SizedBox(height: 16),
                      AuraBouton(libelle: 'Chercher une mise à jour', icone: Icons.system_update_rounded, principal: false, onPressed: _chercherMiseAJour),
                      if (_messageMaj != null) ...[
                        const SizedBox(height: 8),
                        Panneau(couleur: AuraCouleurs.jaune, child: Text(_messageMaj!, style: AuraTexte.corps(14, poids: FontWeight.w900))),
                      ],
                    ],
                    const SizedBox(height: 16),
                    Text(
                      'Aura compte de façon anonyme les ouvertures, les cartes jouées et les séances validées, pour devenir plus amusant. Ni nom, ni e-mail, ni titre de film.',
                      style: AuraTexte.corps(12, couleur: AuraCouleurs.creme),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Importer son historique Letterboxd : les films déjà vus ne sont plus
/// proposés. Au téléphone (choisir un fichier sur la télé n'a pas de sens).
class _Historique extends StatefulWidget {
  const _Historique();

  @override
  State<_Historique> createState() => _HistoriqueState();
}

class _HistoriqueState extends State<_Historique> {
  String? _message;
  bool _enCours = false;

  Future<void> _importer() async {
    final etat = PorteeEtat.lire(context);
    setState(() {
      _enCours = true;
      _message = null;
    });
    try {
      final choix = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip', 'csv'], withData: true);
      final fichier = choix?.files.firstOrNull;
      if (fichier?.bytes == null) {
        _message = null;
      } else {
        final films = Historique.lireExport(fichier!.bytes!, fichier.name);
        if (films.isEmpty) {
          _message = 'Aucun film trouvé dans ce fichier. Choisis le .zip exporté par Letterboxd (ou watched.csv).';
        } else {
          final nouveaux = await etat.importerHistorique(films);
          _message = '$nouveaux film${nouveaux > 1 ? 's' : ''} importé${nouveaux > 1 ? 's' : ''} : Aura ne te les proposera plus.';
        }
      }
    } catch (_) {
      _message = 'Ce fichier n\'a pas pu être lu. Choisis le .zip exporté par Letterboxd.';
    }
    if (mounted) setState(() => _enCours = false);
  }

  @override
  Widget build(BuildContext context) {
    final etat = PorteeEtat.of(context);
    final n = etat.historique.length;
    return Panneau(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('TON HISTORIQUE LETTERBOXD', style: AuraTexte.titre(16)),
        const SizedBox(height: 6),
        Text(
          n == 0
              ? 'Importe les films que tu as déjà vus : Aura ne te les proposera plus. Sur Letterboxd : Paramètres, Import et export, « Export your data », puis choisis ici le fichier .zip reçu.'
              : '$n films de ton historique sont connus d\'Aura : ils ne te seront plus proposés.',
          style: AuraTexte.corps(13),
        ),
        const SizedBox(height: 10),
        if (estTele(context))
          Text('L\'import se fait depuis le téléphone.', style: AuraTexte.corps(13, poids: FontWeight.w900))
        else
          AuraBouton(libelle: _enCours ? 'Lecture…' : 'Importer depuis Letterboxd', principal: false, onPressed: _enCours ? null : _importer),
        if (n > 0) ...[
          const SizedBox(height: 8),
          AuraBouton(libelle: 'Effacer l\'historique importé', principal: false, onPressed: () => etat.effacerHistorique()),
        ],
        if (_message != null) ...[
          const SizedBox(height: 8),
          Text(_message!, style: AuraTexte.corps(14, poids: FontWeight.w900)),
        ],
      ]),
    );
  }
}
