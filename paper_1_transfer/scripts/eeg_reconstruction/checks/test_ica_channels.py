"""Checks ica_channels.py, the census of the channels each recording's ICA decomposed, on
synthetic histories.

The histories are real compound files, written here with a minimal writer, so the pass reads
them through history.History and olefile as it reads the archived ones. They cover the usual
chain in every session, an interpolation node read from its Parameters (as a container of
items, and as repeated elements beside a list of every channel) or from its description, one
that cannot be read, one whose only list is a spline's neighbours, one below the ICA, a
description holding a byte that is not UTF-8, one that holds its channels under the ICA's tag
(NamesChosenChannels), one below the ICA whose parameters cannot be read, identically named
sibling pipelines told apart by their segment counts, a Reprocess Backup that keeps the live
node's paths, a history split across two files, a framed recording, exports that lead to
different ICA nodes, a chain with two nodes named for the ICA and one with none, a header
without a history path, a path no history holds and a history that is not a compound file. The
unit checks add negated names, a list of every channel beside a description and a stream that
cannot be read. The pass's log goes to a stream that encodes ASCII only. Nothing is written
outside a temporary folder, and no real recording is read.

Run from paper_1_transfer/scripts/eeg_reconstruction:
    python -B checks/test_ica_channels.py
"""
from __future__ import annotations

import io
import os
import re
import struct
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import ica_channels as ic  # noqa: E402


def ok(cond, msg):
    if not cond:
        print(f'FAIL: {msg}')
        sys.exit(1)
    print(f'PASS: {msg}')


# ------------------------------------------------------------------ compound files
SECTOR, MINI, CUTOFF = 512, 64, 4096
FREESECT, ENDOFCHAIN, FATSECT, NOSTREAM = 0xFFFFFFFF, 0xFFFFFFFE, 0xFFFFFFFD, 0xFFFFFFFF


def write_cfb(path: Path, root: dict) -> None:
    """Write a version-3 compound file (512-byte sectors). ``root`` and every storage are
    {'streams': {name: bytes}, 'storages': {name: storage}}. Streams under 4,096 bytes go to the
    mini stream, as the format requires; siblings are chained through their right links, which
    olefile accepts."""
    entries = []

    def add(name, typ, node=None, data=b''):
        i = len(entries)
        entries.append(dict(name=name, type=typ, data=data, left=NOSTREAM, right=NOSTREAM,
                            child=NOSTREAM, start=0, size=0))
        if node is not None:
            kids = [add(k, 2, data=v) for k, v in node['streams'].items()]
            kids += [add(k, 1, node=v) for k, v in node['storages'].items()]
            if kids:
                entries[i]['child'] = kids[0]
                for a, b in zip(kids, kids[1:]):
                    entries[a]['right'] = b
        return i
    add('Root Entry', 5, node=root)
    big, mini, fat, minifat = bytearray(), bytearray(), [], []
    for e in entries:
        if e['type'] != 2:
            continue
        d = e['data']
        e['size'] = len(d)
        if not d:
            e['start'] = ENDOFCHAIN
        elif len(d) < CUTOFF:
            n = -(-len(d) // MINI)
            e['start'] = len(minifat)
            minifat += [len(minifat) + k + 1 for k in range(n - 1)] + [ENDOFCHAIN]
            mini += d + b'\0' * (n * MINI - len(d))
        else:
            n = -(-len(d) // SECTOR)
            e['start'] = len(fat)
            fat += [len(fat) + k + 1 for k in range(n - 1)] + [ENDOFCHAIN]
            big += d + b'\0' * (n * SECTOR - len(d))

    def sectors(n):
        s = len(fat)
        fat.extend([s + k + 1 for k in range(n - 1)] + [ENDOFCHAIN])
        return s
    n_ms = -(-len(mini) // SECTOR)
    entries[0]['start'], entries[0]['size'] = (sectors(n_ms), len(mini)) if n_ms else (ENDOFCHAIN, 0)
    mini += b'\0' * (n_ms * SECTOR - len(mini))
    mf = struct.pack(f'<{len(minifat)}I', *minifat)
    n_mf = -(-len(mf) // SECTOR)
    mf_start = sectors(n_mf) if n_mf else ENDOFCHAIN
    mf += b'\xff' * (n_mf * SECTOR - len(mf))
    n_dir = -(-len(entries) // 4)
    dir_start = sectors(n_dir)
    n_fat = 1
    while len(fat) + n_fat > n_fat * 128:
        n_fat += 1
    fat_start = len(fat)
    fat += [FATSECT] * n_fat
    fat += [FREESECT] * (n_fat * 128 - len(fat))
    d = bytearray()
    for e in entries:
        b = bytearray(128)
        nm = e['name'].encode('utf-16-le')
        b[:len(nm)] = nm
        struct.pack_into('<HBB3I', b, 64, len(nm) + 2, e['type'], 1, e['left'], e['right'], e['child'])
        struct.pack_into('<IQ', b, 116, e['start'], e['size'])
        d += b
    for _ in range(n_dir * 4 - len(entries)):
        b = bytearray(128)
        struct.pack_into('<3I', b, 68, NOSTREAM, NOSTREAM, NOSTREAM)
        d += b
    h = bytearray(512)
    h[:8] = bytes.fromhex('D0CF11E0A1B11AE1')
    struct.pack_into('<5H', h, 24, 0x3E, 3, 0xFFFE, 9, 6)
    struct.pack_into('<10I', h, 40, 0, n_fat, dir_start, 0, CUTOFF, mf_start, n_mf, ENDOFCHAIN, 0, fat_start)
    struct.pack_into('<109I', h, 76, *([fat_start + k for k in range(n_fat)] + [FREESECT] * (109 - n_fat)))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bytes(h) + bytes(big) + bytes(mini) + mf + bytes(d) + struct.pack(f'<{len(fat)}I', *fat))


# ------------------------------------------------------------------ synthetic histories
XML = '<?xml version="1.0" encoding="utf-16"?>\r\n'
E30 = ['Fp1', 'Fz', 'F3', 'F7', 'FT9', 'FC5', 'FC1', 'C3', 'T7', 'CP5', 'CP1', 'Pz', 'P3', 'P7', 'O1',
       'Oz', 'O2', 'P4', 'P8', 'CP6', 'CP2', 'Cz', 'C4', 'T8', 'FT10', 'FC6', 'FC2', 'F4', 'F8', 'Fp2']
LATER = E30 + ['FCz']                                             # Sessions 3, 4 and 6 exports
S2 = E30 + ['FCz', 'TP9', 'TP10', 'x_dir', 'y_dir', 'z_dir']     # Session 2 exports
BRANCHES, CONDS = ('S1', 'S2'), ('S101', 'S102')


def without(*ch, base=E30):
    return [c for c in base if c not in ch]


def ica_params(chans, extra='<Mode>1</Mode>'):
    return (f'{XML}<OcularCorrectionICA><NamesChosenChannels>'
            + ''.join(f'<string>{c}</string>' for c in chans) + f'</NamesChosenChannels>{extra}</OcularCorrectionICA>')


def node(name, streams=None, kids=()):
    return (name, dict(streams or {}), list(kids))


def segments(n_seg=10):
    """Segmentation S1 and S2, each with an Artifact Rejection node above its tbt nodes."""
    tbl = struct.pack(f'<{2 * n_seg}i', *[v for k in range(n_seg) for v in (600 * k, 600)])
    return [node(f'Segmentation {b}', {'Parameters': f'{XML}<Segmentation><Operation>Marker</Operation></Segmentation>',
                                       'Description': 'Segmentation\r\n'},
                 [node('Artifact Rejection', {'Description': 'Artifact Rejection\r\n'},
                       [node(f'Segmentation {c} tbt', {'SegmentTable': tbl, 'Description': 'Segmentation\r\n'})
                        for c in CONDS])])
            for b in BRANCHES]


def chain(ica, mid=(), below=(), ica_node=None, n_seg=10, inspection='Raw Data Inspection', extra_above=()):
    """The children of the raw-data root: [extra_above >] Raw Data Inspection > New Reference
    > [mid >] Filters > Ocular Correction ICA > [below >] Segmentation S1/S2 > ... Each node in
    mid, below and extra_above is a (name, streams) pair and nests in the next."""
    kids = segments(n_seg)
    for name, st in reversed(list(below)):
        kids = [node(name, st, kids)]
    name, st = ica_node or ('Ocular Correction ICA', {'Parameters': ica_params(ica),
                                                      'Description': 'Ocular Correction ICA\r\n'})
    kids = [node(name, st, kids)]
    kids = [node('Filters', {'Parameters': f'{XML}<IIRFilters><IndividualFilters>false</IndividualFilters></IIRFilters>',
                             'Description': '*** IIR Filters ***\r\n'}, kids)]
    for name, st in reversed(list(mid)):
        kids = [node(name, st, kids)]
    kids = [node('New Reference', {'Parameters': b'\x01\x00\x02', 'Description': 'New Reference\r\n'}, kids)]
    kids = [node(inspection, {'Description': 'Raw Data Inspection\r\n'}, kids)]
    for name, st in reversed(list(extra_above)):
        kids = [node(name, st, kids)]
    return kids


def build(stem, children):
    """A history file's tree: the raw-data root of '<stem>' and its children. A node whose
    streams give a FullPath keeps it (a Reprocess Backup shares the live node's path), and
    its children's paths continue from it."""
    def storage(spec, parent_path):
        name, st, kids = spec
        st = dict(st)
        full = st.pop('FullPath', f'{parent_path}/{name}')
        streams = {'Name': name.encode('utf-8') + b'\0', 'FullPath': full.encode('utf-8') + b'\0'}
        streams.update({k: v if isinstance(v, bytes) else v.encode('utf-8') for k, v in st.items()})
        return {'streams': streams, 'storages': {f'Stg_{i + 1}': storage(c, full) for i, c in enumerate(kids)}}
    root = f'{stem}/Raw Data'
    return {'streams': {'FullPath': root.encode() + b'\0'},
            'storages': {f'Stg_{i + 1}': storage(c, root) for i, c in enumerate(children)}}


def history(T, session, stem, children):
    write_cfb(T / 'raw data' / 'EEG' / f'Session {session}' / 'History' / f'{stem}.ehst2', build(stem.split('-')[0], children))


def tbt_path(children, b, c):
    """The node names from the root's child down to tbt node c of branch b (first match)."""
    def walk(specs, trail):
        for name, _, kids in specs:
            t = trail + [name]
            if name == f'Segmentation {c} tbt' and f'Segmentation {b}' in trail:
                return t
            r = walk(kids, t)
            if r:
                return r
        return None
    return walk(children, [])


def exports(T, session, pid, channels, children=None, path_of=None, copy=False, n_seg=10):
    """Header files of the recording's four trial-by-trial exports. Each names the history path
    of its tbt node in ``children``, or what ``path_of(branch, cond)`` gives (None: no path)."""
    d = T / 'raw data' / 'EEG' / f'Session {session}' / 'Export'
    d.mkdir(parents=True, exist_ok=True)
    for b in BRANCHES:
        for c in CONDS:
            hp = path_of(b, c) if path_of else f'{pid}/Raw Data/' + '/'.join(tbt_path(children, b, c))
            stem = f'{pid}_trialbytrial_{b}_{c}' + (' - Copy' if copy else '')
            lines = ['BrainVision Data Exchange Header File Version 2.0']
            if hp is not None:
                lines.append(f'; Data created from history path: {hp}')
            lines += ['', '[Common Infos]', 'Codepage=UTF-8', f'DataFile={stem}.txt', f'MarkerFile={stem}.vmrk',
                      'DataFormat=ASCII', 'DataOrientation=VECTORIZED', 'DataType=TIMEDOMAIN',
                      f'NumberOfChannels={len(channels)}', f'DataPoints={600 * n_seg}', 'SegmentDataPoints=600',
                      'SamplingInterval=2000', '', '[ASCII Infos]', 'DecimalSymbol=,', 'SkipLines=0', 'SkipColumns=1',
                      '', '[Channel Infos]'] + [f'Ch{i}={ch},,0.1,\u00b5V' for i, ch in enumerate(channels, 1)]
            (d / f'{stem}.vhdr').write_bytes(('\r\n'.join(lines) + '\r\n').encode('utf-8'))


def recording(T, session, pid, children, channels=None, **kw):
    history(T, session, str(pid), children)
    exports(T, session, pid, channels or (S2 if session == 2 else LATER), children, **kw)


def interp(params, desc='Topographic Interpolation\r\n', name='Topographic Interpolation'):
    return (name, {'Parameters': params, 'Description': desc})


class Fake:
    """A one-node history for the unit checks: its streams by name."""
    pid = 'fake'

    def __init__(self, streams):
        self.streams = {k: v.encode('utf-8') if isinstance(v, str) else v for k, v in streams.items()}

    def _raw(self, st, name):
        return self.streams.get(name)


lab = set(LATER)
ST = ('Stg_1',)

# ------------------------------------------------------------------ unit checks
ok(ic._words('ChannelsNotInterpolated') == ['channels', 'not', 'interpolated']
   and ic._words('NOTInterpolated_x0020_Channels') == ['not', 'interpolated', 'channels']
   and ic._words('Ocular Correction ICA 2') == ['ocular', 'correction', 'ica'],
   'a name is split into words at camelCase humps, XmlConvert escapes, spaces and digits')
ok(all(map(ic._names_interpolated, ('InterpolatedChannels', 'ChannelsToInterpolate', 'Interpolate',
                                    'Channels to be interpolated', 'Interpolated_x0020_Channels')))
   and not any(map(ic._names_interpolated, ('TopographicInterpolation', 'InterpolationNeighbours', 'NeighbourChannels',
                                            'Channels used for interpolation', 'Neighbours of interpolated channels'))),
   'a name marks the channels to interpolate only by "interpolate(d)", and never a list of neighbours')
ok(not any(map(ic._names_interpolated, ('ChannelsNotInterpolated', 'NoInterpolate', 'NonInterpolatedChannels',
                                        'Channels not to be interpolated', 'ChannelsWithoutInterpolate',
                                        'Exclude_x0020_Interpolated_x0020_Channels', 'InterpolateExcept',
                                        'SkipInterpolate', 'Interpolated channels excluded')))
   and ic._names_interpolated('Interpolated electrodes (known noisy)'),
   'a name with a negating word does not mark the channels to interpolate; a word that only contains one does not count')
x = ic.ET.fromstring('<P><ChannelsToInterpolate><string>CP2</string></ChannelsToInterpolate><Order>4</Order></P>')
ok(ic._channels_in_xml(x, lab) == (['CP2'], True), 'a container named for the channels to interpolate names its list')
x = ic.ET.fromstring('<InterpolateChannels><Channel>Cz</Channel><Channel>CP1</Channel></InterpolateChannels>')
ok(ic._channels_in_xml(x, lab) == (['Cz', 'CP1'], False),
   'a root named for the channels to interpolate does not name the only list under it')
x = ic.ET.fromstring('<P><A><string>CP2</string></A><B><string>T7</string></B></P>')
ok(ic._channels_in_xml(x, lab) == (None, False), 'two lists that do not name interpolation are not guessed between')
x = ic.ET.fromstring('<P><Reference>Cz</Reference><ChannelsToInterpolate><string>CP2</string>'
                     '</ChannelsToInterpolate></P>')
ok(ic._channels_in_xml(x, lab) == (['CP2'], True), 'of several lists, the one named for interpolation is taken')
neg = '<P><ChannelsNotInterpolated><string>CP2</string></ChannelsNotInterpolated></P>'
ok(ic._channels_in_xml(ic.ET.fromstring(neg), lab) == (['CP2'], False)
   and ic.interpolated_channels(Fake({'Parameters': XML + neg, 'Description': 'Topographic Interpolation'}), ST, lab) is None,
   'a list whose tag says its channels were not interpolated is not named for interpolation, and alone gives nothing')
ok(ic._channels_in_description('Topographic Interpolation\r\nInterpolated channels: CP2, T7\r\n', lab) == ['CP2', 'T7']
   and ic._channels_in_description('Interpolated electrodes:\r\nCP2\r\nT7\r\nLambda: 1e-5\r\n', lab) == ['CP2', 'T7'],
   'a description line naming the interpolated channels is read, with the lines of labels that follow it')
ok(ic._channels_in_description('Channels used for interpolation: CP1 Cz\r\n', lab) is None
   and ic._channels_in_description('Method: interpolated channels CP2\r\n', lab) is None,
   'a line naming the channels used for the interpolation, or naming them only after its colon, is not read')
ok(ic._channels_in_description('Topographic Interpolation\r\nChannels not interpolated: Fp1, Fp2\r\n', lab) is None
   and ic._channels_in_description('Channels not interpolated: Fp1\r\nInterpolated channels: CP2\r\n', lab) == ['CP2'],
   'a description line whose label says its channels were not interpolated is passed over')
ok(ic._channels_in_description('Interpolated channels: all except CP2\r\n', lab) is None,
   'nor is a description line read whose value has a negating word')
# The Topographic Interpolation node's own description: one channel and its position a line.
topo = ('*** Topographic Interpolation ***\r\nInterpolation Type: triangle\r\n'
        'The following channels were interpolated:\r\n    CP2 at (rad,theta,phi): (    1,    31   -46)\r\n'
        'Interpolated Unit: \u00b5V\r\nRef Name Used:     \r\nmastoids\r\nKeep old channels?   Yes\r\n')
topo2 = topo.replace('-46)\r\n', '-46)\r\n    O1 at (rad,theta,phi): (    1,   -90    72)\r\n')
ok(ic._channels_in_description(topo, lab) == ['CP2'] and ic._channels_in_description(topo2, lab) == ['CP2', 'O1'],
   "the Topographic Interpolation description, a channel and its position a line, is read")
ok(ic._channels_in_description(topo.replace('    CP2 at', '    XX9 at'), lab) is None,
   'a positioned line whose label is not a channel of the recording ends the list')
topo_xml = (f'{XML}<ParametersWithMap><Channels><Channel><Name>CP2</Name><RefName /></Channel></Channels>'
            '<KeepOld>true</KeepOld></ParametersWithMap>')
ok(ic.interpolated_channels(Fake({'Parameters': topo_xml, 'Description': topo}), ST, lab) == ['CP2']
   and ic.interpolated_channels(Fake({'Parameters': topo_xml, 'Description': topo2}), ST, lab) is None,
   'its unnamed channel list is taken when that description names the same channels, and not otherwise')
both = (f'{XML}<P><A><string>CP2</string></A></P>', 'Topographic Interpolation\r\nInterpolated channels: CP2\r\n')
ok(ic.interpolated_channels(Fake({'Parameters': both[0], 'Description': both[1]}), ST, lab) == ['CP2'],
   'an unnamed list is taken when the description names the same channels')
ok(ic.interpolated_channels(Fake({'Parameters': both[0], 'Description': 'Interpolated channels: T7\r\n'}), ST, lab) is None,
   'a list and a description that disagree leave the node unread')
nb = f'{XML}<P><Neighbours><string>CP1</string><string>Cz</string><string>Pz</string></Neighbours></P>'
ok(ic.interpolated_channels(Fake({'Parameters': nb, 'Description': 'Topographic Interpolation'}), ST, lab) is None,
   'a list of neighbours is not taken for the interpolated channels')
ok(ic.interpolated_channels(Fake({'Parameters': f'{XML}<P><Reference>Cz</Reference></P>', 'Description': ''}), ST, lab)
   is None, 'nor is a one-channel setting')
ok(ic.interpolated_channels(Fake({'Parameters': f'{XML}<P><InterpolatedChannels><string>CP2</string>'
                                                '</InterpolatedChannels></P>', 'Description': ''}), ST, lab) == ['CP2'],
   'a list named for the channels to interpolate is taken without the description')
half = f'{XML}<P><ChannelsToInterpolate>' + ''.join(f'<string>{c}</string>' for c in LATER[:16]) + '</ChannelsToInterpolate></P>'
ok(ic.interpolated_channels(Fake({'Parameters': half, 'Description': ''}), ST, lab) is None,
   'a list of half the channels is not taken for the interpolated ones')
enabled = ('<TopographicInterpolation>' + ''.join(f'<Enabled_x0020_Channels>{c}</Enabled_x0020_Channels>' for c in LATER)
           + '</TopographicInterpolation>')
ok(ic.interpolated_channels(Fake({'Parameters': XML + enabled,
                                  'Description': 'Topographic Interpolation\r\nInterpolated channels: CP2\r\n'}),
                            ST, lab) == ['CP2'],
   'a list of every channel that is not named for interpolation does not veto a description line naming the channels')
ok(ic._channels_in_xml(ic.ET.fromstring(enabled), lab) == (None, False)
   and ic.interpolated_channels(Fake({'Parameters': XML + enabled, 'Description': 'Topographic Interpolation'}),
                                ST, lab) is None,
   'such a list is set aside, and is never taken for the interpolated channels')
ok(ic.interpolated_channels(Fake({'Parameters': b'\x01\x02', 'Description': 'Topographic Interpolation'}), ST, lab) is None
   and ic.interpolated_channels(Fake({'Parameters': f'{XML}<P><A>CP2</A', 'Description': 'Interpolated channels: CP2'}),
                                ST, lab) == ['CP2'],
   'binary Parameters and a silent description give nothing; malformed XML leaves the description to be read')
ok(ic.is_interpolation(Fake({'Name': 'Topographic Interpolation'}), ST)
   and ic.is_interpolation(Fake({'Name': 'Fix CP2', 'Description': '\r\nTopographic Interpolation\r\n'}), ST)
   and not ic.is_interpolation(Fake({'Name': 'Filters', 'Description': '*** IIR Filters ***'}), ST),
   'an interpolation node is known by its name or the title of its description')
ok(ic.is_ica(Fake({'Name': 'Ocular Correction ICA'}), ST)
   and ic.is_ica(Fake({'Name': 'OC 2', 'Description': '\r\nOcular Correction ICA\r\n'}), ST)
   and not ic.is_ica(Fake({'Name': 'Spherical Spline Interpolation', 'Description': 'Topographic Interpolation'}), ST)
   and not ic.is_ica(Fake({'Name': 'Ocular Correction', 'Description': 'Ocular Correction'}), ST),
   'an ICA node is known by the word "ICA" in its name or description title, not by the letters (Spherical)')


class Unreadable(Fake):
    """A node whose Parameters stream cannot be read."""
    def _raw(self, st, name):
        if name == 'Parameters':
            raise OSError('a stream that cannot be read')
        return super()._raw(st, name)


ok(ic._node_text(Unreadable({'Description': 'Topographic Interpolation'}), ST)
   == ['    (parameters could not be read: OSError)', '    Topographic Interpolation'],
   'a stream read for the log that cannot be read gives a placeholder line, not an exception')
os.environ['LES_STORE'] = '/store'
ok(ic.default_out().as_posix().endswith('/store/paper_1_transfer/results/_ica_channels.csv'),
   'the record goes to the store\'s results folder')
del os.environ['LES_STORE']

# ------------------------------------------------------------------ the pass, end to end
with tempfile.TemporaryDirectory() as tmp:
    T = Path(tmp)
    os.environ['LES_DATA_ROOT'] = str(T)
    cp2 = interp(f'{XML}<TopographicInterpolation><ChannelsToInterpolate><string>CP2</string></ChannelsToInterpolate>'
                 '<Order>4</Order></TopographicInterpolation>', 'Topographic Interpolation\r\nInterpolated channels: CP2\r\n')

    # Session 2. 10: the usual chain, all 32 electrodes. 12: the pipeline sits in the split file
    # 12-continued, and 12.ehst2 holds another chain. 20: TP10 interpolated, read from the
    # description because the Parameters are binary.
    recording(T, 2, 10, chain(E30 + ['TP9', 'TP10']))
    c12 = chain(E30 + ['TP9', 'TP10'])
    history(T, 2, '12', [node('Raw Data Inspection', {'Description': 'Raw Data Inspection\r\n'})])
    history(T, 2, '12-continued', c12)
    exports(T, 2, 12, S2, c12)
    recording(T, 2, 20, chain(E30 + ['TP9'], mid=[interp(b'\x01\x02', 'Topographic Interpolation\r\nInterpolated '
                                                                       'channels: TP10\r\n')]))

    # Session 3. 16: the usual chain, beside '- Copy' exports. 48: a history that processed
    # another recording (58's), as it stands. 53: a stale twin with nine segments and another
    # channel list, the live pipeline, and a Reprocess Backup sharing the live paths. 58: CP2
    # interpolated before the ICA. 61: the two branches' exports below different ICA nodes.
    # 62: a framed recording.
    c16 = chain(E30)
    recording(T, 3, 16, c16)
    exports(T, 3, 16, LATER, c16, copy=True)
    recording(T, 3, 48, chain(without('CP2'), mid=[cp2]))
    twin = chain(without('O2'), n_seg=9)
    live = chain(E30)
    backup = chain(without('Fp1'), inspection='Raw Data Inspection Reprocess Backup')
    backup[0][1]['FullPath'] = '53/Raw Data/Raw Data Inspection'
    history(T, 3, '53', twin + live + backup)
    exports(T, 3, 53, LATER, live)
    recording(T, 3, 58, chain(without('CP2'), mid=[cp2]))
    c61 = chain(E30)
    filters = c61[0][2][0][2]                            # Raw Data Inspection > New Reference > [Filters]
    other = chain(without('T8'))[0][2][0][2][0]
    filters.append(('Filters 2',) + other[1:])
    filters[0][2][0][2][:] = [k for k in filters[0][2][0][2] if k[0] == 'Segmentation S1']
    other[2][0][2][:] = [k for k in other[2][0][2] if k[0] == 'Segmentation S2']
    recording(T, 3, 61, c61)
    recording(T, 3, 62, chain(E30, extra_above=[('Edit Markers', {'Description': 'Edit Markers\r\n'}),
                                                 ('Segmentation', {'SegmentTable': struct.pack('<2i', 100, 900000)})]))

    # 65: an interpolation node whose channels neither list nor description gives. 66: one
    # whose only list is a spline's neighbours. 67: interpolation below the ICA. 68: a
    # description holding a Latin-1 byte. 69: an interpolation node that keeps its channels
    # under NamesChosenChannels. 70: as 67, but the interpolation node's Parameters cannot be
    # read (see the run below), and only the log reads them.
    recording(T, 3, 65, chain(without('CP2'), mid=[interp(f'{XML}<TopographicInterpolation><Order>4</Order>'
                                                          '</TopographicInterpolation>',
                                                          'Topographic Interpolation\r\nOrder of splines: 4\r\n')]))
    recording(T, 3, 66, chain(without('CP2'), mid=[interp(nb)]))
    recording(T, 3, 67, chain(E30, below=[cp2]))
    recording(T, 3, 68, chain(without('CP2'), mid=[interp(b'\x01\x02', b'Topographic Interpolation\r\nInterpolated '
                                                                       b'channels: CP2\r\nLambda: 1e-5 \xb5V\r\n')]))
    recording(T, 3, 69, chain(without('CP2'), mid=[interp(f'{XML}<TopographicInterpolation><NamesChosenChannels>'
                                                          '<string>CP2</string></NamesChosenChannels>'
                                                          '</TopographicInterpolation>',
                                                          'Topographic Interpolation\r\nInterpolated channels: CP2\r\n')]))
    recording(T, 3, 70, chain(E30, below=[cp2]))

    # Session 4. 7: T7 and CP2 interpolated, read from repeated elements beside a list of every
    # channel. 34: the usual chain.
    two = interp(f'{XML}<TopographicInterpolation>'
                 + ''.join(f'<Enabled_x0020_Channels>{c}</Enabled_x0020_Channels>' for c in LATER)
                 + '<InterpolatedChannel>T7</InterpolatedChannel><InterpolatedChannel>CP2</InterpolatedChannel>'
                 '</TopographicInterpolation>')
    recording(T, 4, 7, chain(without('T7', 'CP2'), mid=[two]))
    recording(T, 4, 34, chain(E30))

    # Session 6. 5: the usual chain. 31: headers without a history path. 38: a path that no
    # history holds. 40: a second node named for the ICA, with its own channel list, above the
    # usual one. 41: no node named for the ICA (the one that holds the list is called Ocular
    # Correction), and its Filters node's Parameters cannot be read, which only the log reads.
    # 44: a history file that is not a compound file.
    recording(T, 6, 5, chain(E30))
    recording(T, 6, 31, chain(E30), path_of=lambda b, c: None)
    c38 = chain(E30)
    recording(T, 6, 38, c38, path_of=lambda b, c: '38/Raw Data/Raw Data Inspection/Filters/' + '/'.join(
        tbt_path(c38, b, c)[4:]))
    recording(T, 6, 40, chain(E30, mid=[('ICA', {'Parameters': ica_params(E30, '<Steps>512</Steps>').replace(
        'OcularCorrectionICA', 'ICA'), 'Description': 'ICA\r\nInfomax\r\n'})]))
    recording(T, 6, 41, chain(E30, ica_node=('Ocular Correction', {'Parameters': ica_params(E30),
                                                                   'Description': 'Ocular Correction\r\n'})))
    c44 = chain(E30)
    exports(T, 6, 44, LATER, c44)
    (T / 'raw data' / 'EEG' / 'Session 6' / 'History' / '44.ehst2').write_bytes(b'not a compound file')

    # The pass runs with its output going to a stream that encodes ASCII only, strictly, as a
    # log in a C locale without UTF-8 would. The Parameters of 70's interpolation node and of
    # 41's Filters node cannot be read.
    out = T / 'out' / '_ica_channels.csv'
    raw = ic.History._raw
    broken = {('70', b'Topographic Interpolation\0'), ('41', b'Filters\0')}

    def unreadable(self, st, stream):
        if stream == 'Parameters' and (self.pid, raw(self, st, 'Name')) in broken:
            raise OSError('a stream that cannot be read')
        return raw(self, st, stream)
    ic.History._raw = unreadable
    real, sys.stdout = sys.stdout, io.TextIOWrapper(io.BytesIO(), encoding='ascii')
    try:
        wrote = ic.main(['--out', str(out)])
        sys.stdout.flush()
        log = sys.stdout.buffer.getvalue().decode('ascii')
    finally:
        sys.stdout = real
        ic.History._raw = raw

    ok(wrote == out and out.is_file() and [p.name for p in out.parent.iterdir()] == ['_ica_channels.csv'],
       'the pass writes the record where it is told to, and leaves no temporary file')
    ok('\\ufffd' in log, 'a character the log cannot encode is escaped, and the pass goes on')
    text = out.read_bytes().decode('ascii')
    ok('\r' not in text and text.splitlines()[0] == ','.join(ic.COLUMNS),
       'the record has the documented columns, in order, with LF line endings')
    rows = [dict(zip(ic.COLUMNS, ln.split(','))) for ln in text.splitlines()[1:]]
    R = {(int(r['session']), int(r['participant_lab_ID'])): r for r in rows}
    keys = [(int(r['session']), int(r['participant_lab_ID'])) for r in rows]
    ok(keys == sorted(keys) and keys == [(2, 10), (2, 12), (2, 20), (3, 16), (3, 48), (3, 53), (3, 58), (3, 61),
                                         (3, 62), (3, 65), (3, 66), (3, 67), (3, 68), (3, 69), (3, 70), (4, 7),
                                         (4, 34), (6, 5), (6, 31), (6, 38), (6, 40), (6, 41), (6, 44)],
       'one row per participant-session with exports, by session and lab ID')

    def is_row(k, n, chans, n_int, interp_ch='', note='', n_exp='4'):
        r = R[k]
        return (r['n_ica_channels'] == n and r['ica_channels'] == ' '.join(chans) and r['n_exports'] == n_exp
                and r['n_interpolation_nodes'] == n_int and r['interpolated_channels'] == interp_ch and r['note'] == note)
    ok(is_row((2, 10), '32', E30 + ['TP9', 'TP10'], '0'), 'Session 2 gives its 32 electrodes, without FCz')
    ok(is_row((2, 12), '32', E30 + ['TP9', 'TP10'], '0'), 'a pipeline held in a split history file is found')
    ok(is_row((2, 20), '31', E30 + ['TP9'], '1', 'TP10'),
       'an interpolated channel is read from the description when the Parameters are binary')
    ok(is_row((3, 16), '30', E30, '0'), 'the usual chain gives its 30 channels and no interpolation')
    ok(R[(3, 16)]['n_exports'] == '4', 'a "- Copy" export is not counted')
    ok(is_row((3, 58), '29', without('CP2'), '1', 'CP2'), 'an interpolated CP2 left out of the ICA gives 29 channels and names CP2')
    ok(is_row((3, 48), '29', without('CP2'), '1', 'CP2'), 'a history that processed another recording is recorded as it stands')
    ok(is_row((3, 53), '30', E30, '0'),
       'the pipeline whose segments match the export is read, not a stale twin or a Reprocess Backup')
    ok(is_row((3, 61), '', [], '', note='the exports lead to ICA nodes that decompose different channels'),
       'exports below different ICA nodes give no count, and say why')
    ok(is_row((3, 62), '30', E30, '0'), 'a framed recording is read')
    ok(is_row((3, 65), '29', without('CP2'), '1', note='an interpolation node before the ICA could not be read')
       and 'S3/65: interpolation node in history 65, above the ICA, could not be read' in log
       and '<Order>4</Order>' in log and 'Order of splines: 4' in log,
       'an interpolation node that cannot be read is counted, named in the note and not guessed, and the log shows it')
    ok(is_row((3, 66), '29', without('CP2'), '1', note='an interpolation node before the ICA could not be read')
       and '<Neighbours><string>CP1</string>' in log,
       'a list of neighbours leaves the node unread, and the log shows its parameters')
    ok(is_row((3, 67), '30', E30, '0') and 'S3/67: interpolation node in history 67, below the ICA, so not recorded' in log,
       'an interpolation below the ICA is not recorded as preceding it, and the log lists it')
    ok(is_row((3, 68), '29', without('CP2'), '1', 'CP2'), 'a description holding a byte that is not UTF-8 is still read')
    ok(is_row((3, 69), '29', without('CP2'), '1', 'CP2')
       and 'S3/69: interpolation node in history 69, above the ICA, read as CP2' in log
       and '<NamesChosenChannels><string>CP2</string></NamesChosenChannels>' in log,
       'an interpolation node that holds a NamesChosenChannels list is not taken for a second ICA, and is read')
    ok(is_row((3, 70), '30', E30, '0')
       and 'S3/70: interpolation node in history 70, below the ICA, so not recorded' in log
       and '    (parameters could not be read: OSError)' in log,
       'a stream that only the log reads and that cannot be read leaves the row as it is, and the log says so')
    ok(is_row((4, 7), '28', without('T7', 'CP2'), '1', 'T7 CP2'),
       'two interpolated channels are read from repeated elements beside a list of every channel')
    ok(is_row((4, 34), '30', E30, '0') and is_row((6, 5), '30', E30, '0'), 'Sessions 4 and 6 are read')
    ok(is_row((6, 31), '', [], '', note='an export header names no history path'), 'a header without a history path gives no count')
    ok(is_row((6, 38), '', [], '', note='no history holds the path an export names'), 'a path that no history holds gives no count')
    ok(is_row((6, 40), '', [], '', note='2 ICA nodes on an export chain')
       and log.count('S6/40: 2 ICA nodes on an export chain in history 40') == 1
       and 'node "ICA", title "ICA": named for the ICA, holds a NamesChosenChannels list; its parameters:' in log
       and 'node "Ocular Correction ICA", title "Ocular Correction ICA": named for the ICA, holds a' in log
       and '<Steps>512</Steps>' in log and '<Mode>1</Mode>' in log,
       'two ICA nodes on a chain give no count, and the log shows each one\'s name, title and parameters once')
    ok(is_row((6, 41), '', [], '', note='0 ICA nodes on an export chain')
       and 'S6/41: 0 ICA nodes on an export chain in history 41' in log
       and 'node "Ocular Correction", title "Ocular Correction": not named for the ICA, holds a NamesChosenChannels' in log,
       'a channel list in a node not named for the ICA is not taken for the ICA\'s, and the log shows that node')
    block = log[log.index('S6/41: 0 ICA nodes'):].split('\nS')[0]          # up to the next unindented line
    ok('\n    (a node on the chain could not be read: OSError)' in block,
       'a node whose parameters only that log reads and cannot be read gives a placeholder there, not a failed row')
    ok(R[(6, 44)]['n_ica_channels'] == '' and re.fullmatch(r'reading failed \(\w+\)', R[(6, 44)]['note'])
       and 'S6/44: ERROR' in log, 'a history that cannot be read gives no count, a note and the error in the log')
    ok('Session 3: 12 recordings; channels decomposed: 29 in 6, 30 in 5' in log and 'Recordings with a note: 8' in log,
       'the log ends with a summary by session and the recordings with a note')
    ok(not re.search(r'[A-Z][a-z]+ [A-Z][a-z]+|Interpolation|Ocular|Raw Data|\d{5,}', text),
       'the record holds no node name, no description and no long number such as a date')

    # A session without exports stops the pass before it writes anything.
    for f in (T / 'raw data' / 'EEG' / 'Session 4' / 'Export').iterdir():
        f.unlink()
    out2 = T / 'out2' / '_ica_channels.csv'
    real, sys.stdout = sys.stdout, io.StringIO()
    try:
        ic.main(['--out', str(out2)])
        stopped = False
    except SystemExit as e:
        stopped = 'no trial-by-trial exports' in str(e)
    finally:
        sys.stdout = real
    ok(stopped and not out2.exists(), 'a session without exports stops the pass before it writes')
    del os.environ['LES_DATA_ROOT']

print('\nAll ICA channel census checks passed.')
