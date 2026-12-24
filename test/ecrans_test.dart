// Tests d'écrans : on ouvre l'appli comme un joueur, sur un téléphone et
// sur une télé, et on vérifie qu'aucun écran ne plante ni ne déborde.
// (Un débordement de mise en page fait échouer le test.)

import 'dart:convert';

import 'package:aura/app.dart';
import 'package:aura/models/modeles.dart';
import 'package:aura/screens/premier_soir.dart';
import 'package:aura/screens/reglages.dart';
import 'package:aura/screens/revelation.dart';
import 'package:aura/services/affiche.dart';
import 'package:aura/services/etat.dart';
import 'package:aura/services/sources.dart';
import 'package:aura/theme/aura_theme.dart';
import 'package:aura/widgets/aura_widgets.dart';
import 'package:aura/services/premier_soir.dart';
import 'package:flutter/foundation.dart';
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

/// Les polices de l'appli, pour mesurer la vraie place des blocs.
Future<void> _vraiesPolices() async {
  final manifeste = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifeste) {
    final chargeur = FontLoader(f['family'] as String);
    for (final p in f['fonts'] as List) {
      chargeur.addFont(rootBundle.load(p['asset'] as String));
    }
    await chargeur.load();
  }
}

/// Le bouton qui a le focus, et qui se voit à l'écran.
void _focusSur(String libelle) {
  final foyer = FocusManager.instance.primaryFocus!;
  expect(foyer, isNot(isA<FocusScopeNode>()), reason: 'aucun bouton n\'a le focus, « $libelle » attendu');
  final cible = find.descendant(of: find.byElementPredicate((e) => e == foyer.context), matching: find.text(libelle));
  expect(cible, findsWidgets, reason: 'focus attendu sur « $libelle »');
  expect(cible.first.hitTestable(), findsOneWidget, reason: '« $libelle » est hors de l\'écran');
}

Future<void> _ok(WidgetTester t) async {
  await t.sendKeyEvent(LogicalKeyboardKey.select);
  await _patienter(t, 2);
}

Future<void> _fleche(WidgetTester t, LogicalKeyboardKey k) async {
  await t.sendKeyEvent(k);
  await t.pump(const Duration(milliseconds: 200));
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

        Future<void> ok() => _ok(t);
        _focusSur('OUI, JE ME CONNECTE');
        await ok();
        _focusSur('Avec un code');
        await t.binding.handlePopRoute();
        await _patienter(t, 1);
        _focusSur('OUI, JE ME CONNECTE');
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await ok();
        expect(find.text('CHOISIS TA CARTE !'), findsWidgets);
        await ok(); // la carte du dessus, sans toucher une flèche
        _focusSur('4');
        for (var i = 0; i < 4 && find.text('Faire le test').evaluate().isEmpty; i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await t.pump();
          if (FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<AuraBouton>()?.libelle.startsWith('C\'est parti') ?? false) await ok();
        }
        _focusSur('Faire le test');
      });

      testWidgets('R69 le Bluff est acquis dès la réponse, et OK ne valide pas la séance derrière', (t) async {
        _taille(t, taille, densite);
        for (final gagner in [true, false]) {
          final etat = await _etat({'accueil_fait': true, 'test_a_faire': true});
          await t.pumpWidget(AuraApp(key: UniqueKey(), etat: etat));
          await _patienter(t);
          await _toucher(t, find.text('ENTRER DANS LA SALLE'));
          await _toucher(t, find.text('TIRER MES 3 CARTES'));
          await _toucher(t, find.text('JOUER CETTE CARTE !'));
          await _toucher(t, find.text('C\'EST PARTI, JE LE REGARDE'));
          _focusSur('Faire le test');
          await _ok(t);
          for (final _ in TestSpectateur.questions) {
            await _ok(t);
          }
          await _patienter(t, 2);
          await _ok(t); // garder la figurine
          final synopsis = t.widgetList<ChoixLarge>(find.byType(ChoixLarge)).map((c) => c.libelle).toList();
          expect(synopsis, hasLength(3));
          final choix = synopsis.firstWhere((s) => BluffDePop.fauxDePop.contains(s) != gagner);
          await _toucher(t, find.text(choix));
          expect((etat.testAFaire, etat.jokerBluff), (false, gagner));
          _focusSur('RETOUR AU JEU');
          await t.binding.handlePopRoute(); // Retour, sans passer par le bouton
          await _patienter(t, 2);
          expect(etat.profil, TestSpectateur.resultat([for (final q in TestSpectateur.questions) q.reponses.first.$2]));
          expect(find.text('Faire le test'), findsNothing);
          _focusSur('4');
          await _ok(t);
          expect(etat.billets, isEmpty, reason: 'un OK de trop ne valide pas un film qui commence');
        }
        expect(t.takeException(), isNull);
      });

      testWidgets('R69 « Non merci » retire le test et laisse le focus sur la note', (t) async {
        _taille(t, taille, densite);
        final etat = await _etat({'accueil_fait': true, 'test_a_faire': true});
        await t.pumpWidget(AuraApp(etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _toucher(t, find.text('TIRER MES 3 CARTES'));
        await _toucher(t, find.text('JOUER CETTE CARTE !'));
        await _toucher(t, find.text('C\'EST PARTI, JE LE REGARDE'));
        // Avec la police des tests, plus large, « Non merci » passe à la ligne au téléphone.
        await _fleche(t, taille.width >= 900 ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowDown);
        _focusSur('Non merci');
        await _ok(t);
        expect(etat.testAFaire, isFalse);
        _focusSur('4');
        await _ok(t);
        expect(etat.billets, isEmpty);
      });

      testWidgets('R10 une étape qui change sous une fenêtre garde le focus au retour', (t) async {
        _taille(t, taille, densite);
        final etape = ValueNotifier('a');
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ValueListenableBuilder(
                valueListenable: etape,
                builder: (_, e, __) => EtapeAnimee(
                  etape: e,
                  duree: const Duration(milliseconds: 220),
                  child: AuraBouton(libelle: e, autofocus: true, onPressed: () {}),
                ),
              ),
            ),
          ),
        ));
        await t.pump();
        _focusSur('A');
        showDialog<void>(context: t.element(find.byType(EtapeAnimee)), builder: (_) => AuraBouton(libelle: 'fenêtre', autofocus: true, onPressed: () {}));
        await _patienter(t, 1);
        _focusSur('FENÊTRE');
        etape.value = 'b';
        await _patienter(t, 1);
        _focusSur('FENÊTRE');
        await t.binding.handlePopRoute();
        await _patienter(t, 1);
        _focusSur('B');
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


  testWidgets('R69 sur la télé, la connexion par code se fait toute à la télécommande', (t) async {
    _taille(t, const Size(960, 540), 2);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      // Adresse connue : rien à taper, le premier OK affiche le code.
      for (final connue in [true, false]) {
        final etat = await _etat({if (connue) 'jf_adresse': 'https://srv/jellyfin'});
        await t.pumpWidget(AuraApp(key: UniqueKey(), etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _ok(t);
        if (connue) {
          _focusSur('AFFICHER MON CODE');
          expect(find.byType(TextField), findsNothing);
          await _fleche(t, LogicalKeyboardKey.arrowDown);
        } else {
          _focusSur('Avec un code');
          await _fleche(t, LogicalKeyboardKey.arrowDown); // le champ
          await _fleche(t, LogicalKeyboardKey.arrowDown);
          _focusSur('AFFICHER MON CODE');
          await _fleche(t, LogicalKeyboardKey.arrowUp);
          await t.testTextInput.receiveAction(TextInputAction.done);
          await t.pump(const Duration(milliseconds: 200));
          _focusSur('AFFICHER MON CODE');
          await _fleche(t, LogicalKeyboardKey.arrowDown);
        }
        _focusSur('PLUS TARD, MONTRE-MOI MES CARTES');
        if (connue) {
          await _fleche(t, LogicalKeyboardKey.arrowUp);
          await _fleche(t, LogicalKeyboardKey.arrowUp);
          _focusSur('Changer');
          await _ok(t);
          expect(t.widget<TextField>(find.byType(TextField)).focusNode!.hasPrimaryFocus, isTrue, reason: '« Changer » mène au champ');
          await _fleche(t, LogicalKeyboardKey.arrowUp);
          _focusSur('Avec un code');
        }
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('R69 « Plus tard » pendant la connexion : le jeu ne change pas de films dans le dos', (t) async {
    _taille(t, const Size(390, 844), 3);
    await http.runWithClient(() async {
      final etat = await _etat({'jf_adresse': 'https://srv/jellyfin'});
      await t.pumpWidget(AuraApp(etat: etat));
      await _patienter(t);
      await _toucher(t, find.text('ENTRER DANS LA SALLE'));
      await _toucher(t, find.text('OUI, JE ME CONNECTE'));
      await _toucher(t, find.text('ME CONNECTER'));
      await _toucher(t, find.text('PLUS TARD, MONTRE-MOI MES CARTES'));
      await _patienter(t, 12);
      expect(etat.mode, ModeJeu.demo);
      expect(find.textContaining('Rire ·'), findsOneWidget, reason: 'la première main est une envie de rire');
    }, () => MockClient((r) async {
          if (r.url.path.endsWith('/AuthenticateByName')) return http.Response(jsonEncode({'AccessToken': 'j', 'User': {'Id': 'u1'}}), 200);
          await Future<void>.delayed(const Duration(seconds: 8));
          return http.Response(jsonEncode({'Items': <Object>[]}), 200);
        }));
  });

  testWidgets('R10 sur la télé, le bouton du code garde le focus, serveur lent ou refus', (t) async {
    _taille(t, const Size(960, 540), 2);
    for (final refus in [false, true]) {
      await http.runWithClient(() async {
        final etat = await _etat({'jf_adresse': 'https://srv/jellyfin'});
        await t.pumpWidget(AuraApp(key: UniqueKey(), etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        await _ok(t);
        await t.sendKeyEvent(LogicalKeyboardKey.select);
        await t.pump(const Duration(milliseconds: 100));
        _focusSur('DEMANDE EN COURS…');
        await _patienter(t, 10);
        if (refus) {
          expect(find.textContaining('Quick Connect n\'est pas activé').hitTestable(), findsOneWidget);
          _focusSur('AFFICHER MON CODE');
        } else {
          expect(find.text('123456'), findsOneWidget);
          _focusSur('NOUVEAU CODE');
          await _ok(t);
          _focusSur('NOUVEAU CODE');
        }
        await t.pumpWidget(const SizedBox());
      }, () => MockClient((r) async {
            await Future<void>.delayed(const Duration(milliseconds: 400));
            if (refus) return http.Response('', 401);
            if (r.url.path.endsWith('/Initiate')) return http.Response(jsonEncode({'Secret': 's', 'Code': '123456'}), 200);
            return http.Response(jsonEncode({'Authenticated': false}), 200);
          }));
    }
  });

  testWidgets('R13 Réglages quittés pendant la connexion : elle va au bout ; « Sélection Aura » l\'abandonne', (t) async {
    _taille(t, const Size(390, 844), 3);
    for (final abandon in [false, true]) {
      await http.runWithClient(() async {
        final etat = await _etat({'accueil_fait': true, 'jf_adresse': 'https://srv/jellyfin'});
        await t.pumpWidget(PorteeEtat(key: UniqueKey(), etat: etat, child: const MaterialApp(home: Scaffold())));
        final nav = t.state<NavigatorState>(find.byType(Navigator));
        nav.push(MaterialPageRoute<void>(builder: (_) => const ReglagesEcran()));
        await _patienter(t, 1);
        await _toucher(t, find.text('Ma bibliothèque VJOD'));
        await _toucher(t, find.text('ME CONNECTER'));
        if (abandon) {
          await _toucher(t, find.text('Sélection Aura'));
        } else {
          nav.pop();
        }
        await _patienter(t, 60);
        expect(etat.mode, abandon ? ModeJeu.demo : ModeJeu.vjod);
        expect(t.takeException(), isNull);
      }, () => MockClient((r) async {
            if (r.url.path.endsWith('/AuthenticateByName')) return http.Response(jsonEncode({'AccessToken': 'j', 'User': {'Id': 'u1'}}), 200);
            await Future<void>.delayed(const Duration(seconds: 4));
            return http.Response(jsonEncode({'Items': <Object>[]}), 200);
          }));
    }
  });

  testWidgets('R69 Bluff : un double OK laisse lire le verdict, un double « Retour au jeu » ne ferme qu\'un écran', (t) async {
    _taille(t, const Size(960, 540), 2);
    final etat = await _etat({'accueil_fait': true, 'test_a_faire': true});
    await t.pumpWidget(PorteeEtat(etat: etat, child: const MaterialApp(home: Scaffold(body: Text('le jeu')))));
    t.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(builder: (_) => const PremierSoirEcran(testSeul: true)));
    await _patienter(t, 1);
    for (final _ in TestSpectateur.questions) {
      await _ok(t);
    }
    await _patienter(t, 2);
    await _ok(t);
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await t.pump(const Duration(milliseconds: 150));
    await t.sendKeyEvent(LogicalKeyboardKey.select);
    await _patienter(t, 1);
    _focusSur('RETOUR AU JEU');
    // Deux appuis dans la même image.
    final retour = t.widget<AuraBouton>(find.widgetWithText(AuraBouton, 'RETOUR AU JEU')).onPressed!;
    retour();
    retour();
    await _patienter(t, 1);
    expect(find.text('le jeu'), findsOneWidget);
  });

  group('Avec les vraies polices', () {
    // Avant le test : chargées en plein dessin, elles laissent une image en attente.
    setUpAll(_vraiesPolices);

    testWidgets('R69 petit téléphone : le bouton entier se voit, et la main s\'ouvre en haut', (t) async {
      // Avec et sans les barres d'Android, qui mangent 72 points.
      for (final (taille, barres) in [
        for (final h in [640.0, 680.0, 720.0, 760.0, 800.0]) ...[(Size(360, h), false), (Size(360, h), true)],
      ]) {
        _taille(t, taille, 2);
        t.view.padding = barres ? const FakeViewPadding(top: 48, bottom: 96) : FakeViewPadding.zero;
        t.view.viewPadding = t.view.padding;
        final etat = await _etat({'accueil_fait': true});
        await t.pumpWidget(AuraApp(key: UniqueKey(), etat: etat));
        await _patienter(t);
        await _toucher(t, find.text('ENTRER DANS LA SALLE'));
        final bouton = find.widgetWithText(AuraBouton, 'TIRER MES 3 CARTES');
        final bas = t.getBottomLeft(bouton);
        expect(find.descendant(of: bouton, matching: find.byType(Text)).hitTestable(), findsOneWidget, reason: '$taille, barres : $barres');
        expect(bas.dy, lessThanOrEqualTo(t.getRect(find.byType(SingleChildScrollView).first).bottom), reason: '$taille, barres : $barres');
        await t.tap(bouton);
        await _patienter(t, 1);
        if (taille.height >= 800) expect(t.getTopLeft(find.text('CHOISIS TA CARTE !').first).dy, greaterThan(0));
      }
    });
  });
}
