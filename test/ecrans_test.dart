// Tests d'écrans : on ouvre l'appli comme un joueur, sur un téléphone et
// sur une télé, et on vérifie qu'aucun écran ne plante ni ne déborde.
// (Un débordement de mise en page fait échouer le test.)

import 'dart:convert';

import 'package:aura/app.dart';
import 'package:aura/models/modeles.dart';
import 'package:aura/screens/revelation.dart';
import 'package:aura/services/affiche.dart';
import 'package:aura/services/etat.dart';
import 'package:aura/services/sources.dart';
import 'package:aura/theme/aura_theme.dart';
import 'package:aura/widgets/aura_widgets.dart';
import 'package:aura/services/premier_soir.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<EtatJeu> _etat([Map<String, Object> valeurs = const {}]) async {
  SharedPreferences.setMockInitialValues(valeurs);
  return EtatJeu(await SharedPreferences.getInstance());
}

/// Laisse passer le temps des animations (sans attendre la fin des
/// animations qui tournent en boucle, comme Pop qui se dandine).
Future<void> _patienter(WidgetTester t, [int secondes = 3]) async {
  for (var i = 0; i < secondes * 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _toucher(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await t.pump(const Duration(milliseconds: 100));
  await t.tap(f.first);
  await _patienter(t, 1);
}

void _taille(WidgetTester t, Size logique, double densite) {
  t.view.physicalSize = logique * densite;
  t.view.devicePixelRatio = densite;
  addTearDown(t.view.reset);
}

void main() {
  for (final (nom, taille, densite) in [('téléphone', const Size(390, 844), 3.0), ('télé', const Size(960, 540), 2.0)]) {
    group('Sur $nom', () {
      testWidgets('R68 connexion refusée : Ce soir le dit et mène aux Réglages', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat({'accueil_fait': true, 'mode': 'vjod', 'jf_adresse': 'https://srv/jellyfin', 'jf_utilisateur': 'u1', 'jf_jeton': 'j'});
        await etat.commencerSeance(
          const CarteDefi(
            type: TypeCarte.retro,
            defi: 'Défi',
            indice: '',
            cases: 1,
            joker: '',
            film: Film(id: 'tmdb:603', titre: 'Matrix', tmdbId: 603, source: SourceFilm.catalogueVjod),
            bulleDePop: '',
          ),
          pronostic: 4,
        );
        await etat.verifierSeances(client: MockClient((_) async => http.Response('', 401)));
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _patienter(t);
        expect(find.textContaining('Reconnecte-toi'), findsOneWidget);
        await _toucher(t, find.text('Ouvrir les Réglages'));
        expect(find.text('RÉGLAGES'), findsWidgets);
        expect(t.takeException(), isNull);
      });

      testWidgets('R69 ouverture, première main tout de suite, puis tous les onglets', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat();
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        expect(find.text('BIENVENUE DANS AURA !'), findsWidgets);
        await _toucher(t, find.text('NON, MONTRE-MOI MES CARTES'));
        expect(etat.accueilFait, isTrue);
        await _patienter(t, 1);
        expect(find.text('CHOISIS TA CARTE !'), findsWidgets, reason: 'les trois cartes sont là, sans rien toucher de plus');
        for (final onglet in ['MA SAISON', 'LA SEMAINE', 'ENSEMBLE', 'CE SOIR']) {
          await _toucher(t, find.text(onglet));
          expect(t.takeException(), isNull, reason: onglet);
        }
        await _patienter(t);
      });

      testWidgets('une soirée complète : tirage, carte, billet, plateau', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat({'accueil_fait': true, 'tout_ouvert': true});
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        expect(find.text('CE SOIR POUR TOI').evaluate().isNotEmpty || find.text('Pour toi').evaluate().isNotEmpty, isTrue);
        expect(find.text('TU TE METS COMBIEN ?'), findsOneWidget);
        await _toucher(t, find.descendant(of: find.byType(Pastille), matching: find.text('7')));
        await _toucher(t, find.text('TIRER MES 3 CARTES'));
        expect(find.text('CHOISIS TA CARTE !'), findsWidgets);
        await _toucher(t, find.text('JOUER CETTE CARTE !'));
        expect(find.text('CARTE RÉVÉLÉE !'), findsOneWidget);
        await _toucher(t, find.text('C\'EST PARTI, JE LE REGARDE'));
        expect(etat.enCours, hasLength(1));
        await _toucher(t, find.text('VALIDER ET AVANCER MON PION'));
        await _patienter(t);
        expect(etat.billets, hasLength(1));
        expect(etat.billets.single.niveau, 7);
        expect(etat.position, 4, reason: 'niveau 7 : 3 cases');
        expect(etat.enCours, isEmpty);
      });

      testWidgets('R69 le premier soir en entier : carte, puis test, figurine et Bluff', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat();
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _toucher(t, find.text('NON, MONTRE-MOI MES CARTES'));
        await _patienter(t, 1);
        expect(find.text('QUEL SPECTATEUR ES-TU ?'), findsNothing);
        await _toucher(t, find.text('JOUER CETTE CARTE !'));
        await _toucher(t, find.text('C\'EST PARTI, JE LE REGARDE'));
        await _toucher(t, find.text('Faire le test'));
        await _patienter(t, 1);
        for (final q in TestSpectateur.questions) {
          await _toucher(t, find.text(q.reponses.first.$1));
        }
        await _patienter(t, 2);
        await _toucher(t, find.text('GARDER ET JOUER CONTRE POP'));
        await _patienter(t, 2);
        // Le Bluff : on choisit le premier synopsis, puis on revient au jeu.
        final faux = BluffDePop.fauxDePop.firstWhere((f) => find.text(f).evaluate().isNotEmpty);
        await _toucher(t, find.text(faux));
        await _toucher(t, find.text('RETOUR AU JEU'));
        await _patienter(t, 1);
        expect(etat.testAFaire, isFalse);
        expect(find.text('Faire le test'), findsNothing);
        expect(find.text('VALIDER ET AVANCER MON PION'), findsOneWidget, reason: 'la soirée reprend où elle en était');
        expect(t.takeException(), isNull);
      });

      testWidgets('R69 à l\'accueil, un code VJOD accepté mène aux cartes ; un échec se dit', (t) async {
        _taille(t, taille, densite);
        var panne = true;
        await http.runWithClient(() async {
          final etat = await _etat({'jf_adresse': 'https://srv/jellyfin'});
          await t.pumpWidget(AuraApp(etat: etat));
          await _patienter(t);
          await _toucher(t, find.text('ENTRER DANS LA SALLE'));
          await _toucher(t, find.text('OUI, JE ME CONNECTE'));
          await _toucher(t, find.text('Avec un code'));
          await _toucher(t, find.text('AFFICHER MON CODE'));
          expect(find.text('123456'), findsOneWidget);
          await _patienter(t, 4);
          expect(find.textContaining('refusé la connexion'), findsOneWidget, reason: 'code accepté mais connexion refusée : pas de silence');
          expect(etat.accueilFait, isFalse);
          panne = false;
          await _toucher(t, find.text('AFFICHER MON CODE'));
          await _patienter(t, 5);
          expect(etat.mode, ModeJeu.vjod);
          expect(etat.accueilFait, isTrue);
          expect(find.text('CHOISIS TA CARTE !'), findsWidgets);
          expect(t.takeException(), isNull);
        }, () => MockClient((r) async {
              final p = r.url.path;
              Object? j;
              if (p.endsWith('/QuickConnect/Initiate')) j = {'Secret': 's', 'Code': '123456'};
              if (p.endsWith('/QuickConnect/Connect')) j = {'Authenticated': true};
              if (p.endsWith('/AuthenticateWithQuickConnect') && !panne) j = {'AccessToken': 'j', 'User': {'Id': 'u1'}};
              if (p.endsWith('/Users/u1/Items')) {
                j = {
                  'Items': [
                    for (var i = 0; i < 12; i++)
                      {'Id': 'f$i', 'Name': 'Film $i', 'ProductionYear': 1960 + 5 * i, 'RunTimeTicks': 66000000000, 'CommunityRating': 8.0, 'Genres': ['Comedy'], 'ProductionLocations': ['France']},
                  ],
                };
              }
              return j == null ? http.Response('', 500) : http.Response(jsonEncode(j), 200);
            }));
      });

      testWidgets('R69 le bouton qui tire les cartes se voit sans défiler', (t) async {
        _taille(t, taille, densite);
        for (final reglages in <Map<String, Object>>[{}, {'tout_ouvert': true}]) {
          final etat = await _etat({'accueil_fait': true, ...reglages});
          await t.pumpWidget(AuraApp(key: UniqueKey(), etat: etat));
          await _patienter(t);
          await _toucher(t, find.text('ENTRER DANS LA SALLE'));
          await _patienter(t, 1);
          expect(find.text('TIRER MES 3 CARTES').hitTestable(), findsOneWidget, reason: '$reglages');
        }
      });

      testWidgets('R10 à la télécommande : le focus est posé et visible à chaque étape', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat();
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));

        /// Le bouton qui a le focus, et qui se voit à l'écran.
        void focusSur(String libelle) {
          final foyer = FocusManager.instance.primaryFocus!.context!;
          final cible = find.descendant(of: find.byElementPredicate((e) => e == foyer), matching: find.text(libelle));
          expect(cible, findsWidgets, reason: 'focus attendu sur « $libelle »');
          expect(cible.first.hitTestable(), findsOneWidget, reason: '« $libelle » est hors de l\'écran');
        }

        Future<void> ok() async {
          await t.sendKeyEvent(LogicalKeyboardKey.select);
          await _patienter(t, 2);
        }

        focusSur('OUI, JE ME CONNECTE');
        await ok();
        focusSur('Avec un code');
        await t.binding.handlePopRoute();
        await _patienter(t, 1);
        focusSur('OUI, JE ME CONNECTE');
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await ok();
        expect(find.text('CHOISIS TA CARTE !'), findsWidgets);
        await ok(); // la carte du dessus, sans toucher une flèche
        focusSur('4');
        for (var i = 0; i < 4 && find.text('Faire le test').evaluate().isEmpty; i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await t.pump();
          if (FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<AuraBouton>()?.libelle.startsWith('C\'est parti') ?? false) await ok();
        }
        focusSur('Faire le test');
      });

      testWidgets('la Révélation du dimanche se déroule jusqu\'au bout', (t) async {
        _taille(t, taille, densite);
        final affiche = Affiche.de(DateTime(2026, 11, 8), await SourceDemo().catalogue(), EtatJeu.jourDe)!;
        final etat = await _etat({'accueil_fait': true, 'curseur_${affiche.semaine}': 9});
        await t.pumpWidget(PorteeEtat(
          etat: etat,
          child: MaterialApp(theme: construireTheme(), home: Builder(builder: (c) => Scaffold(
            body: Center(child: TextButton(
              onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => RevelationEcran(affiche: affiche))),
              child: const Text('ouvrir'),
            )),
          ))),
        ));
        await _toucher(t, find.text('ouvrir'));
        for (var i = 0; i < 3; i++) {
          await _toucher(t, find.text('SUITE'));
          await _patienter(t, 2);
        }
        expect(etat.revelationFaite(affiche.semaine), isTrue);
        await _toucher(t, find.text('À LA SEMAINE PROCHAINE !'));
        await _patienter(t, 2);
        expect(find.text('ouvrir'), findsOneWidget);
      });

      testWidgets('Juste un film : trois idées, on en change une puis toutes', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat({'accueil_fait': true});
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _toucher(t, find.textContaining('PAS ENVIE DE JOUER'));
        await _patienter(t, 2);
        expect(find.text('JUSTE UN FILM'), findsWidgets);
        expect(find.text('UNE AUTRE IDÉE'), findsNWidgets(3));
        await _toucher(t, find.text('UNE AUTRE IDÉE'));
        await _toucher(t, find.text('Réfléchir'));
        await _toucher(t, find.text('TROIS AUTRES IDÉES'));
        expect(find.text('UNE AUTRE IDÉE'), findsNWidgets(3));
        expect(etat.enCours, isEmpty);
        expect(etat.billets, isEmpty);
        expect(t.takeException(), isNull);
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await _patienter(t, 2);
      });

      testWidgets('La Soirée jeu ouvre le Duel du canapé sans souci', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat({'accueil_fait': true});
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _toucher(t, find.textContaining('SOIRÉE JEU'));
        await _patienter(t, 1);
        await _toucher(t, find.textContaining('LE DUEL DU CANAPÉ'));
        await _toucher(t, find.text('C\'EST PARTI'));
        await _patienter(t, 1);
        expect(t.takeException(), isNull);
        t.state<NavigatorState>(find.byType(Navigator).first).pop();
        await _patienter(t, 2);
      });
    });
  }
}
