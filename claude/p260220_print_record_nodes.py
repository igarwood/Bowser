"""
Print all unique (node, body_type, span_names) combinations seen in the 260220 behave files.
This is a read-only diagnostic — it does not write anything.
"""
import sys
import struct
import pathlib
import collections
import json

sys.path.insert(0, '/vol/brains/raid')
from procThalamus_indie import RecordReader, read_record, is_capturefile

DAY_DIR = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220')

recs = sorted(
    [f for f in DAY_DIR.iterdir()
     if f.name.startswith('behave') and f.suffix != '.novideo' and is_capturefile(f)],
    key=lambda r: r.name
)
print(f'Found {len(recs)} behave files: {[r.name for r in recs]}\n')

for rec in recs:
    print(f'=== {rec.name} ===')
    # Track: node -> set of (body_type, span_names_tuple)
    node_info = collections.defaultdict(set)
    count = collections.Counter()

    with RecordReader(rec, False, False) as rr:
        for record in rr:
            body = record.WhichOneof('body')
            node = record.node or '(no node)'
            count[(node, body)] += 1

            if body == 'analog':
                span_names = tuple(s.name for s in record.analog.spans)
                node_info[(node, body)].add(span_names)
            else:
                node_info[(node, body)].add(())

    # Print sorted summary
    for (node, body), span_set in sorted(node_info.items()):
        n = count[(node, body)]
        if span_set == {()}:
            print(f'  node={node!r:30s}  body={body!r:10s}  count={n}')
        else:
            for spans in sorted(span_set):
                print(f'  node={node!r:30s}  body={body!r:10s}  count={n}  spans={list(spans)}')
    print()
