# labterra

The same pipeline steps as `anvil/`, for [Lab Terra](https://github.com/kundajelab) -- the lab's own
Terra-style runner over Cromwell on the lab machines, Sherlock, Nautilus and GCP Batch. A step appears here when
it needs to differ from the AnVIL version; everything else is run from `anvil/` unchanged.

| step | why it differs |
|---|---|
| `motif_hit_calling` | one call of the pipeline script covers every lambda and both heads, instead of one call each; and the inputs may be the ENCODE portal's own AWS copies rather than paths on a shared filesystem. The runtime block also carries `runtime_minutes`, which Lab Terra's Sherlock and Nautilus backends read and AnVIL ignores. |

## motif_hit_calling

**One call for the whole grid.** The AnVIL step calls `motif_hit_calling.sh` once per head and lambda, so
`finemo extract-regions-bpnet-h5` runs eight times over the same two contribution files. Here each head's
regions are extracted once and every lambda of that head reuses them. The output directory names, the tar and
everything downstream are unchanged.

**Inputs may be ENCODE files on AWS.** The five data inputs are `String`, and each may be a path the backend
mounts, an `https://` URL, or an `s3://` URI. An `s3://` URI is rewritten to the bucket's public HTTPS form and
fetched with `curl`, so the portal's own copies need no AWS client and no credentials. Where the portal
publishes a tar -- the contribution scores, and the TF-MoDISco runs of both heads -- the tar is fetched and
unpacked once, keyed by URL, however many heads and lambdas read from it.

The portal also publishes the region set as the model's 1,000 bp windows themselves, three columns, while
`finemo` reads NarrowPeak and centres on `peak_start + peak_summit`. A file with fewer than ten columns is
rewritten with the summit at the midpoint, which reproduces the identical windows, so either form can be given.

**The portal's pattern names are mapped back.** Its `sequence motifs` h5 names every pattern after the
experiment it came from, so without this a report row and every figure path read
`pos_patterns.ENCSR000DZF_ChIP_MAX_GM12878_ENCSR419HPN_counts_pattern_0`. `motif_names.py` writes the two-column
map that `finemo`'s `-N` takes, and both `call-hits` and `report` get it, so the output says
`pos_patterns.pattern_0` -- the name the release's own hit files carry, which also makes `motif_name` directly
comparable with them.

Checked on ENCSR828TVO, both heads and five lambdas: the mean-fold contribution h5 inside the portal's tar is
bit-identical to the copy on Oak, and the run from `s3://encode-public` produces `hits.tsv` files that are
byte-identical to the run from local paths.

One cost to know: the portal ships all five folds in the same tar as the mean, so a task pulls about 4.5 GB per
experiment where a local run reads 0.6 GB per head. The portal's fold_mean contribution **bigWig** is a ninth of
that and `finemo extract-regions-bw` consumes it, but it is a different code path and needs a genome fasta.

Run a step with the `labterra` CLI rather than through the Terra UI:

```bash
L=/oak/stanford/groups/akundaje/vir/projects/lab_terra/app/bin/labterra
$L upsert-table <workspace> released_experiment <table.tsv>
$L put-config <workspace> labterra/motif_hit_calling/motif_hit_calling.config.json
$L submit <workspace> lab-terra/motif_hit_calling released_experiment <row> --backend Kali --dry-run
```
