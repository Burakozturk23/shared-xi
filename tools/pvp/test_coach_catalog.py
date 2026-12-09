"""Coach criteria in the PvP catalog (run: py -3 -m unittest tools/pvp/test_coach_catalog.py).

Unit tests for the overlap rule, then checks on the generated functions/config/pvp_catalog.json.gz
(regenerate with `py -3 tools/pvp/build_catalog.py`).
"""
import gzip
import json
import os
import sys
import unittest

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import build_catalog as B  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
TEN = {'c1': [{'clubId': '141', 'start': '1996-07-01', 'end': '2000-06-30'},
              {'clubId': '141', 'start': '2011-06-08', 'end': '2013-09-24'}]}


class OverlapTests(unittest.TestCase):
    def test_overlap_by_one_day_matches(self):
        spells = {'p1': [('141', '2000-06-30', '2003-06-30')], 'p2': [('141', '1990-01-01', '1996-07-01')],
                  'p3': [('141', '2000-07-01', '2001-01-01')]}
        self.assertEqual(B.coach_members(spells, TEN, {}, '2026-11-08')['c1'], {'p1', 'p2'})

    def test_spell_between_two_tenures_does_not_match(self):
        spells = {'p1': [('141', '2003-01-01', '2010-12-31')], 'p2': [('141', '2012-01-01', '2012-06-30')]}
        self.assertEqual(B.coach_members(spells, TEN, {}, '2026-11-08')['c1'], {'p2'})

    def test_open_ended_spell_is_ongoing(self):
        ten = {'c2': [{'clubId': '141', 'start': '2022-06-23', 'end': None}]}
        spells = {'p1': [('141', '2019-01-01', None)], 'p2': [('141', '2010-01-01', '2015-01-01')]}
        self.assertEqual(B.coach_members(spells, ten, {}, '2026-11-08')['c2'], {'p1'})

    def test_spell_at_a_twin_club_id_counts(self):
        spells = {'p1': [('1000000141', '1997-01-01', '1998-01-01')]}
        self.assertEqual(B.coach_members(spells, TEN, {'141': ['1000000141']}, '2026-11-08')['c1'], {'p1'})

    def test_spell_without_start_is_ignored(self):
        self.assertEqual(B.coach_members({'p1': [('141', '', '1998-01-01')]}, TEN, {}, '2026-11-08')['c1'], set())

    def test_year_only_end_and_single_year_spells_match_without_summer_leak(self):
        ten = {
            'zidane': [{'clubId': '418', 'start': '2016-01-04', 'end': '2018-06-30'}],
            'mou': [{'clubId': '418', 'start': '2010-05-31', 'end': '2013-06-30'}],
        }
        spells = {
            'left_2016': [('418', '2014', '2016')],      # overlaps Zidane (2016-01-04 <= 2016-06-30)
            'one_yr': [('418', '2016', '2016')],         # 1-year spell overlaps Zidane
            'joined_2013': [('418', '2013', '2017')],    # joined summer 2013 -> must NOT match Mou
        }
        res = B.coach_members(spells, ten, {}, '2026-12-03')
        self.assertEqual(res['zidane'], {'left_2016', 'one_yr', 'joined_2013'})
        self.assertEqual(res['mou'], set())


def catalog():
    with gzip.open(os.path.join(ROOT, 'functions', 'config', 'pvp_catalog.json.gz'), 'rt', encoding='utf-8') as f:
        return json.load(f)


class CatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.c = catalog()
        cls.members = {}
        for pid, p in cls.c['players'].items():
            for k in p.get('coaches', []):
                cls.members.setdefault('coach:' + k, set()).add(pid)

    def coach_keys(self, keys):
        return [k for k in keys if k.startswith('coach:')]

    def test_coach_criteria_have_the_agreed_shape(self):
        terim = self.c['criteria']['coach:coach_171']
        self.assertEqual({k: terim[k] for k in ('id', 'type', 'value', 'label')},
                         {'id': 'coach:coach_171', 'type': 'coach', 'value': 'coach_171', 'label': 'Fatih Terim'})
        self.assertEqual(self.c['criteria']['coach:coach_0'].get('avatarKey'), 'pep_guardiola_coach')

    def test_ineligible_coach_not_on_boards(self):
        def eligible(k):
            m = self.members.get(k, set())
            return len(m) >= 15 and sum(1 for i in m if self.c['players'][i]['rank'] <= 3000) >= 5
        used = {k for g in self.c['grids'] for k in self.coach_keys(g['rows'] + g['cols'])}
        used |= {k for p in self.c['pairs'] for k in self.coach_keys(p['criteria'])}
        self.assertTrue(used)
        self.assertEqual([k for k in used if not eligible(k)], [])

    def test_board_mix_and_no_coach_cross(self):
        grids = self.c['grids']
        self.assertEqual(len(grids), 300)
        counts = []
        for g in grids:
            r, c = self.coach_keys(g['rows']), self.coach_keys(g['cols'])
            self.assertFalse(r and c, g['id'])
            counts.append(len(r) + len(c))
            for ans in g['answers']:
                self.assertGreaterEqual(len(ans), 3)
        self.assertLessEqual(max(counts), 2)
        share = sum(1 for n in counts if n) / 300
        self.assertTrue(0.65 <= share <= 0.85, share)
        self.assertGreater(sum(1 for n in counts if n == 2), 0)

    def test_coach_cells_hold_real_members(self):
        for g in self.c['grids']:
            cells = [(a, b) for a in g['rows'] for b in g['cols']]
            for (a, b), ans in zip(cells, g['answers']):
                for k in (a, b):
                    if k.startswith('coach:'):
                        self.assertTrue(set(ans) <= self.members[k], (g['id'], k))

    def test_coach_club_pairs_exist(self):
        pairs = [p for p in self.c['pairs'] if self.coach_keys(p['criteria'])]
        self.assertTrue(pairs)
        self.assertTrue(all(len(p['answers']) >= 6 for p in pairs))

    def test_simeone_has_no_napoli_players(self):
        napoli = [i for i, p in self.c['players'].items() if p['name'] == 'Kevin De Bruyne']
        self.assertTrue(napoli)
        self.assertNotIn('coach_52', self.c['players'][napoli[0]]['coaches'])

    def test_examples(self):
        players = self.c['players']
        checks = [
            ('56386', 'coach_783', '36', 'Volkan Sen: Ertuğrul Sağlam x Fenerbahce'),
            ('56386', 'coach_117', '20', 'Volkan Sen: Vítor Pereira x Bursaspor'),
            ('4673', 'wd_Q738962', '418', 'Wesley Sneijder: Mustafa Denizli x Real Madrid'),
            ('4673', 'coach_27', '141', 'Wesley Sneijder: José Mourinho x Galatasaray'),
            ('4000000002', 'coach_171', '131', 'Gheorghe Hagi: Fatih Terim x FC Barcelona'),
            ('7607', 'coach_0', '131', 'Xavi: Pep Guardiola x FC Barcelona'),
            ('7600', 'coach_0', '131', 'Andrés Iniesta: Pep Guardiola x FC Barcelona'),
            ('3207', 'coach_portrait_arsene_wenger', '131', 'Thierry Henry: Arsène Wenger x FC Barcelona'),
            ('4380', 'coach_portrait_arsene_wenger', '36', 'Robin van Persie: Arsène Wenger x Fenerbahce'),
            ('4380', 'coach_117', '11', 'Robin van Persie: Vítor Pereira x Arsenal'),
            ('33706', 'coach_117', '985', 'Nani: Vítor Pereira x Man Utd'),
            ('4000000018', 'coach_52', '141', 'Arda Turan: Diego Simeone x Galatasaray'),
            ('4000000017', 'coach_171', '36', 'Emre Belözoğlu: Fatih Terim x Fenerbahce'),
            ('4000000001', 'coach_269', '36', 'Gökhan Gönül: Şenol Güneş x Fenerbahce'),
            ('4000000019', 'coach_portrait_aykut_kocaman', '36', 'Volkan Demirel: Aykut Kocaman x Fenerbahce'),
            ('4000000029', 'wd_Q76651', '418', 'Roberto Carlos: Christoph Daum x Real Madrid'),
            ('4000000028', 'coach_8', '418', 'Kaká: Carlo Ancelotti x Real Madrid'),
            ('22382', 'coach_portrait_aykut_kocaman', '1082', 'Moussa Sow: Aykut Kocaman x LOSC Lille'),
        ]
        for pid, coach_id, club_id, label in checks:
            p = players[pid]
            self.assertIn(coach_id, p['coaches'], f'missing coach for {label}')
            self.assertIn(club_id, p['clubs'], f'missing club for {label}')


if __name__ == '__main__':
    unittest.main()
