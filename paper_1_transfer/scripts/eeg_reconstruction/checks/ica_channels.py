"""Which channels each recording's ocular-correction ICA decomposed (ISSUES.md R1-14).

The appendix on EEG processing says that the decomposition used the 30 electrodes left after
re-referencing in Sessions 3, 4 and 6, 29 in one Session 3 recording in which CP2 had been
interpolated, and all 32 electrodes in Session 2. Only the Analyzer histories hold those
counts. For every participant-session with trial-by-trial exports in Sessions 2, 3, 4 and 6,
this pass reads the history each export header names and writes one row per recording to
``<store>/paper_1_transfer/results/_ica_channels.csv`` (``<store>`` is ``$LES_STORE``, else
the code root, as for every results file):

    participant_lab_ID, session   the recording, as the export file names give it
    n_exports                     trial-by-trial exports read ('- Copy' files are skipped)
    n_ica_channels, ica_channels  the channels the ICA node was set to decompose
                                  (NamesChosenChannels, the list pipeline.py applies), space-
                                  separated in the node's order
    n_interpolation_nodes         nodes above the ICA node, so before the decomposition, whose
                                  name or description title says that they interpolate
    interpolated_channels         the channels those nodes interpolated, space-separated
    note                          empty, or in fixed words why a value is missing

Nodes are found through the storage nesting and each storage's Name stream, starting from the
history path in the export header, as paper_1_transfer/audit/n7_01_mechanism.py does, because
FullPath strings are not unique in these files (Reprocess Backups share the live nodes' paths,
and some histories hold two identically named pipelines). The history named after the path's
root is read, and so are split files such as '12-continued' whose root carries the same name.
Where identically named pipelines leave several candidates, those whose trial-by-trial node
holds as many segments as the export are kept, and they must agree. The ICA node is the one
node on a chain whose name or description title has the word 'ICA' (Ocular Correction ICA, the
node pipeline.py applies) and whose Parameters hold a NamesChosenChannels list. Other
transforms may store a channel selection under the same tag: they are ordinary nodes, and an
interpolation node among them is read as any other.

An interpolation node's channels are taken from a list in its Parameters only when the list's
element or container is named for the channels to interpolate, or when the description names
the same channels, and from its description only on a line that names the interpolated
channels. A name says so only with 'interpolate' or 'interpolated' and without a negating word
(not, no, non, never, except, without, exclude, excluded, excluding, skip, skipped), and a line
whose value has such a word ('all except CP2') is not read. A list not named so that holds half
the channels or more (every channel enabled, as the Artifact Rejection nodes store them) cannot
be the interpolated ones and is set aside. Any other list, such as the neighbours a spline
uses, leaves the node unread, and the note says so. The format of Analyzer's interpolation
nodes has not been seen in these histories, hence the strict rule: a node it cannot read gives
a note, never a guess.

The log prints the parameters and description of every interpolation node on the chains, above
the ICA or below it, beside what was read from it, so that the reading can be checked against
the history's own account. Where a chain does not lead to one ICA node, it prints the name,
description title and parameters of each node on it that is named for the ICA or holds a
NamesChosenChannels list. What is read only for the log cannot change a row: a stream that
cannot be read there prints a placeholder.

Only export headers and histories are read, never an EEG sample, a marker file or a marker
stream. The record holds lab IDs, session numbers, counts, channel labels (checked against a
label pattern) and fixed notes, and no node name, description or time.

Usage, from the folder above (the cluster job is paper_1_transfer/hpc/00i_ica_channels.slurm):

    python checks/ica_channels.py                  # writes <store>/.../results/_ica_channels.csv
    python checks/ica_channels.py --out FILE.csv   # writes FILE.csv instead

checks/test_ica_channels.py tests it on synthetic histories.
"""
from __future__ import annotations

import argparse
import csv
import glob
import os
import re
import sys
import tempfile
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path

# The reconstruction modules live one level up. This pass sits in checks/ because
# reprocess.code_digest() hashes every module of that folder, and the gate and provenance
# records of the reprocessing and the recovery carry that digest. A new module there would
# stop those records verifying against the current code.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import paths  # noqa: E402
from bv_io import read_header  # noqa: E402
from history import History  # noqa: E402

SESSIONS = (2, 3, 4, 6)
COLUMNS = ['participant_lab_ID', 'session', 'n_exports', 'n_ica_channels', 'ica_channels',
           'n_interpolation_nodes', 'interpolated_channels', 'note']
#: A trial-by-trial export header; '- Copy' files do not match and are not read.
EXPORT_RE = re.compile(r'^(\d+)_trialbytrial_S\d_S10\d\.vhdr$')
#: What a channel label may look like before it is written (Fp1, FCz, TP10, x_dir).
LABEL_RE = re.compile(r'^[A-Za-z][A-Za-z0-9_]{0,15}$')
#: Words with which a tag or a description line says that channels were not interpolated.
NEGATIONS = frozenset({'not', 'no', 'non', 'never', 'except', 'without', 'exclude', 'excluded',
                       'excluding', 'skip', 'skipped'})


def default_out() -> Path:
    store = os.environ.get('LES_STORE')
    return (Path(store) if store else paths.CODE_ROOT) / 'paper_1_transfer' / 'results' / '_ica_channels.csv'


def _say(line: str) -> None:
    """Print one log line. A character the stream cannot encode (a log in a C locale is ASCII)
    is escaped, so a description holding one cannot stop the pass."""
    enc = getattr(sys.stdout, 'encoding', None) or 'ascii'
    sys.stdout.write(line.encode(enc, 'backslashreplace').decode(enc) + '\n')
    sys.stdout.flush()


# ------------------------------------------------------------------ history access
def _text(h: History, st: tuple, stream: str) -> str | None:
    b = h._raw(st, stream)
    return None if b is None else b.decode('utf-8', 'replace').replace('\x00', '')


def _xml(h: History, st: tuple) -> ET.Element | None:
    """A node's Parameters as XML, or None when they are binary, absent or malformed."""
    t = _text(h, st, 'Parameters')
    if t is None or not t.lstrip().startswith('<?xml') or '?>' not in t:
        return None
    try:
        return ET.fromstring(t[t.index('?>') + 2:].strip())
    except ET.ParseError:
        return None


def _name(h: History, st: tuple) -> str:
    """A node's Name stream; for the raw-data root, the last part of its FullPath."""
    if st:
        return _text(h, st, 'Name') or ''
    return (_text(h, st, 'FullPath') or '').split('/')[-1]


def _title(h: History, st: tuple) -> str:
    """The first line of a node's description that is not blank."""
    return next((ln.strip() for ln in (_text(h, st, 'Description') or '').splitlines() if ln.strip()), '')


def _children(h: History) -> dict[tuple, list[tuple]]:
    out: dict[tuple, list[tuple]] = {}
    for st in h.storages:
        if st:
            out.setdefault(st[:-1], []).append(st)
    return out


def resolve(h: History, history_path: str) -> list[tuple]:
    """Every storage reached from the root by the names of the path's nodes after its root
    ('<root>/Raw Data/Raw Data Inspection/...'), matched against each storage's Name."""
    parts = history_path.split('/')
    kids = _children(h)
    cands: list[tuple] = [()]
    for name in parts[2:]:
        cands = [c2 for c in cands for c2 in kids.get(c, []) if _name(h, c2) == name]
    return cands if len(parts) > 2 else []


def histories(session: int, root: str, cache: dict) -> list[History]:
    """The history named after the path's root and any split file '<root>-*' whose own root
    node carries that name."""
    hdir = paths.eeg_dir(session) / 'History'
    out = []
    for stem in [root] + sorted(p.stem for p in hdir.glob(f'{glob.escape(root)}-*.ehst2')):
        if not (hdir / f'{stem}.ehst2').is_file():
            continue
        if stem not in cache:
            cache[stem] = History(stem, session=session)
        h = cache[stem]
        if (_text(h, (), 'FullPath') or '').split('/')[0] == root:
            out.append(h)
    return out


def n_segments(h: History, st: tuple) -> int | None:
    b = h._raw(st, 'SegmentTable')
    return None if b is None else len(b) // 8


# ------------------------------------------------------------------ what a node holds
def _words(name: str) -> list[str]:
    """The words of a tag, label or title, lower-cased. XmlConvert escapes (``_x0020_``) and
    every character that is not a letter separate words, and so does a capital that starts one
    (camelCase): 'ChannelsNotInterpolated' gives channels, not, interpolated."""
    s = re.sub(r'_x[0-9A-Fa-f]{4}_', ' ', name)
    return [w.lower() for w in re.findall(r'[A-Z]+(?![a-z])|[A-Z]?[a-z]+', s)]


def is_ica(h: History, st: tuple) -> bool:
    """A node whose name or description title names the ICA: it has the word 'ICA', as
    'Ocular Correction ICA' has (the letters alone would also find 'Spherical')."""
    return 'ica' in _words(_name(h, st)) or 'ica' in _words(_title(h, st))


def ica_channel_list(h: History, st: tuple) -> list[str] | None:
    """The channels a node's NamesChosenChannels list holds, None when it holds none. Other
    transforms may store a channel selection under that tag, so the list is the ICA's only
    for a node that is_ica() names."""
    x = _xml(h, st)
    e = None if x is None else x.find('NamesChosenChannels')
    return None if e is None else [(c.text or '').strip() for c in e]


def is_interpolation(h: History, st: tuple) -> bool:
    """A node whose name or description title says that it interpolates channels."""
    return 'interpolat' in f'{_name(h, st)} {_title(h, st)}'.lower()


def _names_interpolated(name: str) -> bool:
    """Whether an element tag or a description label names the channels to interpolate: it
    says 'interpolate' or 'interpolated', not merely 'interpolation' (which a list of
    neighbours or a setting may be named for), it does not mention neighbours, and none of its
    words negates ('ChannelsNotInterpolated', 'Channels not interpolated')."""
    w = _words(name)
    s = ''.join(w)
    return 'interpolate' in s and 'neighbo' not in s and not NEGATIONS.intersection(w)


def _dedup(xs: list[str]) -> list[str]:
    return list(dict.fromkeys(xs))


def _channels_in_xml(x: ET.Element, labels: set[str]) -> tuple[list[str] | None, bool]:
    """Channel labels the Parameters list, as a container of items or as elements repeated
    under the root, grouped by parent and element tag, and whether that list is named for the
    channels to interpolate by its tag or its container's (the root's tag names the node, so
    it does not count). A list not so named that holds half the channels or more cannot be the
    interpolated ones, so it is set aside: it neither stands for them nor contradicts the
    description. Of the rest, one group is the answer; of several, the one so named.
    (None, False) when there is no such group or no single one."""
    groups: dict[tuple, list[str]] = {}
    for parent in x.iter():
        for c in parent:
            t = (c.text or '').strip()
            if len(c) == 0 and t in labels:
                groups.setdefault((parent is x, parent.tag, c.tag), []).append(t)
    named = {k for k in groups if _names_interpolated(k[2]) or (not k[0] and _names_interpolated(k[1]))}
    groups = {k: v for k, v in groups.items() if k in named or 2 * len(set(v)) < len(labels)}
    if len(groups) > 1:
        groups = {k: v for k, v in groups.items() if k in named}
    if len(groups) != 1:
        return None, False
    (k, v), = groups.items()
    return _dedup(v), k in named


# A line of Analyzer's Topographic Interpolation description that gives one interpolated
# channel and its position, 'CP2 at (rad,theta,phi): (    1,    31   -46)'.
COORD_LINE_RE = re.compile(r'^\s*(\S+)\s+at\s+\(rad,\s*theta,\s*phi\)', re.I)


def _channels_in_description(text: str, labels: set[str]) -> list[str] | None:
    """Channel labels after the first description line whose label (the text before its
    colon, or the whole line) names the interpolated channels or electrodes: those on that
    line after its colon, then every following line made of labels only or giving one label
    with its position, as the Topographic Interpolation node lists them under 'The following
    channels were interpolated:'. None when there is no such line, it names no channel, or
    its value has a negating word ('all except CP2')."""
    lines = text.splitlines()
    for i, ln in enumerate(lines):
        head, _, rest = ln.partition(':')
        if not (_names_interpolated(head) and re.search(r'channel|electrode', head, re.I)):
            continue
        if NEGATIONS.intersection(_words(rest)):
            return None
        found = [t for t in re.split(r'[\s,;]+', rest) if t in labels]
        for nxt in lines[i + 1:]:
            m = COORD_LINE_RE.match(nxt)
            if m and m.group(1) in labels:
                found.append(m.group(1))
                continue
            toks = [t for t in re.split(r'[\s,;]+', nxt) if t]
            if not toks or not all(t in labels for t in toks):
                break
            found += toks
        return _dedup(found) or None
    return None


def interpolated_channels(h: History, st: tuple, labels: set[str]) -> list[str] | None:
    """The channels an interpolation node interpolated, or None when they cannot be read.

    A list in the Parameters XML is taken when it is named for the channels to interpolate or
    when the description names the same channels; a list in the description, when its line
    names the interpolated channels. Where both can be read they must agree. A list of half
    the channels or more that is not named for interpolation has been set aside by then
    (_channels_in_xml), so it does not stop the description being read. A list of half the
    channels or more is never taken, nor one named otherwise (a spline's neighbours, say) that
    the description does not confirm: the node is then left unread.
    """
    x = _xml(h, st)
    from_xml, named = _channels_in_xml(x, labels) if x is not None else (None, False)
    from_desc = _channels_in_description(_text(h, st, 'Description') or '', labels)
    if from_xml is not None and from_desc is not None:
        got = from_xml if set(from_xml) == set(from_desc) else None
    elif from_xml is not None:
        got = from_xml if named else None
    else:
        got = from_desc
    return got if got and 2 * len(set(got)) < len(labels) else None


# ------------------------------------------------------------------ the log
def _node_text(h: History, st: tuple, streams: tuple = ('Parameters', 'Description')) -> list[str]:
    """A node's parameters (when they are XML) and description, indented for the log. They are
    read for the log only, so a stream that cannot be read gives a placeholder line, not an
    exception that would cost the recording its row."""
    lines = []
    for s in streams:
        try:
            t = _text(h, st, s)
        except Exception as exc:  # the log must not change the row
            lines.append(f'({s.lower()} could not be read: {type(exc).__name__})')
            continue
        if s == 'Parameters' and (t is None or not t.lstrip().startswith('<?xml')):
            lines.append('(parameters not XML)' if t is not None else '(no parameters)')
        else:
            lines += (t or '').splitlines()
    return [f'    {ln}' for ln in lines if ln.strip()]


def _ica_candidates(h: History, chain: list[tuple]) -> list[str]:
    """For the log, where a chain does not lead to one ICA node: each node on it that is named
    for the ICA or holds a NamesChosenChannels list, with its name, description title and
    parameters. Read for the log only, so a node that cannot be read gives a placeholder."""
    out = []
    for st in chain:
        try:
            named, held = is_ica(h, st), ica_channel_list(h, st) is not None
            head = (f'    node "{_name(h, st)}", title "{_title(h, st)}": '
                    f'{"named" if named else "not named"} for the ICA, '
                    f'{"holds a" if held else "holds no"} NamesChosenChannels list; its parameters:')
        except Exception as exc:  # the log must not change the row
            out.append(f'    (a node on the chain could not be read: {type(exc).__name__})')
            continue
        if named or held:
            out += [head] + [f'    {ln}' for ln in _node_text(h, st, ('Parameters',))]
    return out


# ------------------------------------------------------------------ one recording
def census(session: int, pid: int, exports: list[Path]) -> dict:
    """The row of one participant-session, from its trial-by-trial export headers.

    Its log lines are collected while it reads and printed once the row is settled, so
    printing cannot change the row. Nor can what is read only for the log (the parameters and
    description printed beneath a node, the nodes listed where a chain does not lead to one ICA
    node): a stream that cannot be read there gives a placeholder line, not an exception. A
    stream the row needs that cannot be read leaves the row without a count, and the note says
    so.
    """
    row = dict(participant_lab_ID=pid, session=session, n_exports=len(exports), n_ica_channels='',
               ica_channels='', n_interpolation_nodes='', interpolated_channels='', note='')
    tag = f'S{session}/{pid}'
    problems: list[str] = []
    readings: set[tuple] = set()      # (ICA channels, interpolated channels per node above it)
    interp: dict[tuple, list[str] | None] = {}
    cache: dict[str, History] = {}
    seen: set[tuple] = set()
    shown: set[tuple] = set()
    log: list[str] = []
    try:
        headers = [read_header(vh) for vh in exports]
        labels = {c for hd in headers for c in hd.channel_names}
        for hd in headers:
            line = hd.comment_first_line
            if 'history path: ' not in line:
                problems.append('an export header names no history path')
                continue
            hp = line.split('history path: ', 1)[1].strip()
            n_seg = (hd.data_points // hd.segment_data_points
                     if hd.data_points and hd.segment_data_points else None)
            cands = [(h, t) for h in histories(session, hp.split('/')[0], cache) for t in resolve(h, hp)]
            if not cands:
                problems.append('no history holds the path an export names')
                continue
            for h, t in [(h, t) for h, t in cands if n_segments(h, t) == n_seg] or cands:
                chain = [t[:k] for k in range(len(t) + 1)]
                # The ICA node is named for the ICA and holds its channel list. A node that only
                # holds a list under the same tag is an ordinary node, read below as any other.
                lists = [(k, c) for k, st in enumerate(chain)
                         if is_ica(h, st) and (c := ica_channel_list(h, st)) is not None]
                if len(lists) != 1:
                    problems.append(f'{len(lists)} ICA nodes on an export chain')
                    lines = _ica_candidates(h, chain)
                    if (h.pid, *lines) not in shown:
                        shown.add((h.pid, *lines))
                        log += [f'{tag}: {len(lists)} ICA nodes on an export chain in history {h.pid}; '
                                'the nodes on it named for the ICA or holding a NamesChosenChannels list:'] \
                            + (lines or ['    (none)'])
                    continue
                at, chans = lists[0]
                above = []
                for k, st in enumerate(chain):
                    if k == at or not is_interpolation(h, st):
                        continue
                    key = (h.pid, st)
                    if k < at:      # the ICA decomposed this node's output
                        if key not in interp:
                            interp[key] = interpolated_channels(h, st, labels | set(chans))
                        above.append(tuple(interp[key]) if interp[key] is not None else None)
                    if key not in seen:
                        seen.add(key)
                        if k < at:
                            what = ('read as ' + ' '.join(interp[key]) if interp[key] is not None
                                    else 'could not be read')
                            log.append(f'{tag}: interpolation node in history {h.pid}, above the ICA, '
                                       f'{what}; its parameters and description:')
                        else:
                            log.append(f'{tag}: interpolation node in history {h.pid}, below the ICA, '
                                       'so not recorded; its parameters and description:')
                        log += _node_text(h, st)
                readings.add((tuple(chans), tuple(above)))
        if problems:
            row['note'] = '; '.join(sorted(set(problems)))
        elif len({r[0] for r in readings}) != 1:
            row['note'] = 'the exports lead to ICA nodes that decompose different channels'
            for chans in sorted({r[0] for r in readings}, key=lambda s: (len(s), s)):
                log.append(f'{tag}: an ICA node on an export chain decomposes {len(chans)} channels: '
                           + ' '.join(chans))
        elif len(readings) != 1:
            row['note'] = 'the exports lead to different interpolations before the ICA'
        else:
            (chans, above), = readings
            got = _dedup([c for r in above if r is not None for c in r])
            bad = [c for c in (*chans, *got) if not LABEL_RE.match(c)]
            if bad:
                raise ValueError(f'channel labels that cannot be written: {bad!r}')
            row.update(n_ica_channels=len(chans), ica_channels=' '.join(chans),
                       n_interpolation_nodes=len(above), interpolated_channels=' '.join(got))
            if any(r is None for r in above):
                row['note'] = 'an interpolation node before the ICA could not be read'
    except Exception as exc:  # recorded in the row and the log, not hidden
        row.update(n_ica_channels='', ica_channels='', n_interpolation_nodes='', interpolated_channels='',
                   note=f'reading failed ({type(exc).__name__})')
        log.append(f'{tag}: ERROR {exc!r}')
    for ln in log:
        _say(ln)
    return row


# ------------------------------------------------------------------ the run
def _exports_by_recording() -> dict[int, dict[int, list[Path]]]:
    """Session -> lab ID -> export headers. Stops before anything is written if a session has
    none, which is what an unset or wrong LES_DATA_ROOT looks like."""
    out = {}
    for s in SESSIONS:
        d = paths.export_dir(s)
        found: dict[int, list[Path]] = {}
        for p in sorted(d.glob('*_trialbytrial_S*_S10*.vhdr')):
            m = EXPORT_RE.match(p.name)
            if m:
                found.setdefault(int(m.group(1)), []).append(p)
        if not found:
            raise SystemExit(f'no trial-by-trial exports in {d}; is LES_DATA_ROOT set?')
        out[s] = found
    return out


def _write(rows: list[dict], out: Path) -> None:
    """Write the record atomically, with LF line endings as the pull's comparison expects."""
    out.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=out.parent, prefix=f'.{out.name}.', suffix='.tmp')
    try:
        with os.fdopen(fd, 'w', encoding='utf-8', newline='') as f:
            w = csv.DictWriter(f, fieldnames=COLUMNS, lineterminator='\n')
            w.writeheader()
            w.writerows(rows)
        os.replace(tmp, out)
    except BaseException:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def _summary(rows: list[dict]) -> list[str]:
    """The log's last lines: each session's counts, every recording whose count is not the
    session's usual one or that has an interpolation node before the ICA, and every note."""
    out = []
    for s in SESSIONS:
        r = [x for x in rows if x['session'] == s]
        counts = Counter(x['n_ica_channels'] for x in r if x['n_ica_channels'] != '')
        ranked = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))
        txt = ', '.join(f'{n} in {k}' for n, k in ranked)
        out.append(f'Session {s}: {len(r)} recordings; channels decomposed: {txt or "none"}')
        usual = ranked[0][0] if ranked else None
        for x in r:
            if (x['n_ica_channels'] not in ('', usual) or x['interpolated_channels']
                    or x['n_interpolation_nodes'] not in ('', 0)):
                k = x['n_interpolation_nodes']
                read = (f', interpolated: {x["interpolated_channels"]}' if x['interpolated_channels']
                        else ', interpolated channels not read' if k not in ('', 0) else '')
                out.append(f'    S{s}/{x["participant_lab_ID"]}: {x["n_ica_channels"] or "no count"}, '
                           f'{k if k != "" else "?"} interpolation node(s) before the ICA{read}')
    noted = [x for x in rows if x['note']]
    out.append(f'Recordings with a note: {len(noted)}')
    out += [f'    S{x["session"]}/{x["participant_lab_ID"]}: {x["note"]}' for x in noted]
    return out


def main(argv: list[str] | None = None) -> Path:
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', type=Path, default=None, help='record to write (default: the results folder)')
    a = ap.parse_args(argv)
    out = a.out or default_out()
    todo = _exports_by_recording()
    rows = [census(s, pid, files) for s in SESSIONS for pid, files in sorted(todo[s].items())]
    for ln in _summary(rows):
        _say(ln)
    _write(rows, out)
    _say(f'Wrote {out} ({len(rows)} recordings)')
    return out


if __name__ == '__main__':
    main()
