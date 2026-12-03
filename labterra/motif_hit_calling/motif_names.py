#!/usr/bin/env python
"""Map the portal's pattern names back to the plain TF-MoDISco ones (for finemo --motif-names).

    python motif_names.py <seq_motifs.h5> > motif_names.tsv

The ENCODE portal's `sequence motifs` h5 names every pattern after the experiment it came from, so a hit table
and every row and figure path of a report read

    pos_patterns.ENCSR000DZF_ChIP_MAX_GM12878_ENCSR419HPN_counts_pattern_0

where the release's own hit files say `pos_patterns.pattern_0`. `finemo call-hits` and `finemo report` both take
a two-column map through `-N`, so this writes one. Patterns that already have the plain name are left out, and
an h5 with no renamed patterns produces an empty file, which the caller treats as "no map needed".
"""
import re
import sys

try:
    import hdf5plugin  # noqa: F401   the portal's h5 datasets are blosc-compressed
except ImportError:
    pass

import h5py

with h5py.File(sys.argv[1], "r") as f:
    for group in ("pos_patterns", "neg_patterns"):
        if group not in f:
            continue
        for key in f[group]:
            m = re.search(r"(pattern_\d+)$", key)
            if m and key != m.group(1):
                print(f"{group}.{key}\t{group}.{m.group(1)}")
