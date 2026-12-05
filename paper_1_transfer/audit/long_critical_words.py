"""How often the critical word has ten or more characters, by property and grammaticality.

paper_1_transfer/audit/long_critical_words.py

After a critical word of up to nine characters, the presentation script lengthened the
blank that followed it, so that the next word began about 750 ms after the critical
word's onset. After a longer critical word, the blank kept its usual 250 ms, and the next
word began later (the Procedure, and ISSUES.md R1-13). The Procedure states that such long
critical words were exactly as frequent in the grammatical sentences of each property as
in the violations analysed, so that the conditions do not differ in programmed timing.
This script counts them in the stimulus lists the experiment loops read.

Input: the experiment lists of the Norway site, the site of this study, under
session_materials/Session {2,3,4,6}/stimuli/experiment/ (stimulus materials only, no
participant data). Each row is one sentence, with its property, grammaticality, the
position of the critical word (target_word_location, word3 or word4), and each word with
its programmed duration. When the folder is absent from the working tree, as in a sparse
checkout, the tracked copies are read with git show.

A word's characters are counted as 01b_extract_rsvp_timing.R counts them: every character
of the token, punctuation included. The script checks that ten or more characters is the
same as a programmed critical duration of at least 455 ms, the rule's value for ten
characters (250 + 35 x 7 - 40 ms), and stops otherwise.

Output: paper_1_transfer/results/_long_critical_words.csv, one row per property and
grammaticality, with the number of sentences and the number whose critical word has ten or
more characters. Run from anywhere: python -I paper_1_transfer/audit/long_critical_words.py
"""
import csv
import io
import os
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SESSIONS = ['2', '3', '4', '6']
SITE = 'Norway site'
OUT = os.path.join(ROOT, 'paper_1_transfer', 'results', '_long_critical_words.csv')
LONG_CHARS = 10
LONG_MS = 250 + 35 * (LONG_CHARS - 3) - 40
# The lists' labels and the codes the manuscript uses (LES_P1_PROPERTIES in scripts/_config.R).
PROPERTIES = {'gender agreement': 'gender_agreement',
              'differential object marking': 'differential_object_marking',
              'verb-object agreement': 'verb_object_number_agreement'}


def git(*args):
    r = subprocess.run(['git', '-C', ROOT, *args], capture_output=True)
    if r.returncode:
        sys.exit('git %s failed: %s' % (' '.join(args), r.stderr.decode('utf-8', 'replace')))
    return r.stdout


def lists():
    """(path, text) of every Norway-site experiment list, from disk or from HEAD."""
    out = []
    for s in SESSIONS:
        rel = 'session_materials/Session %s/stimuli/experiment' % s
        folder = os.path.join(ROOT, *rel.split('/'))
        if os.path.isdir(folder):
            names = sorted(n for n in os.listdir(folder) if n.startswith(SITE) and n.endswith('.csv'))
            for n in names:
                with open(os.path.join(folder, n), encoding='utf-8-sig') as f:
                    out.append((rel + '/' + n, f.read()))
        else:
            names = git('ls-tree', '-r', '--name-only', 'HEAD', '--', rel).decode('utf-8').splitlines()
            for n in sorted(x for x in names if x.split('/')[-1].startswith(SITE) and x.endswith('.csv')):
                out.append((n, git('show', 'HEAD:' + n).decode('utf-8-sig')))
    return out


def main():
    found = lists()
    if not found:
        sys.exit('no %s experiment list found under session_materials/' % SITE)
    counts = {}
    for path, text in found:
        for r in csv.DictReader(io.StringIO(text)):
            loc = r['target_word_location']
            if loc not in ('word3', 'word4'):
                continue
            prop = PROPERTIES.get(r['grammatical_property'])
            if prop is None:
                sys.exit('unknown property %r in %s' % (r['grammatical_property'], path))
            token = r[loc].strip()
            long_chars = len(token) >= LONG_CHARS
            if long_chars != (int(r[loc + '_duration']) >= LONG_MS):
                sys.exit('%s: the critical word %r has %d characters but a programmed duration of %s ms'
                         % (path, token, len(token), r[loc + '_duration']))
            k = (prop, r['grammaticality'])
            n, n_long = counts.get(k, (0, 0))
            counts[k] = (n + 1, n_long + long_chars)
    with open(OUT, 'w', encoding='utf-8', newline='') as f:
        w = csv.writer(f, lineterminator='\n')
        w.writerow(['property', 'grammaticality', 'n_sentences', 'n_long_critical'])
        for (prop, g), (n, n_long) in sorted(counts.items()):
            w.writerow([prop, g, n, n_long])
    print('[long_critical_words] %d lists, %d sentences; wrote %s'
          % (len(found), sum(v[0] for v in counts.values()), os.path.relpath(OUT, ROOT)))


if __name__ == '__main__':
    main()
