# labterra

The same pipeline steps as `anvil/`, for [Lab Terra](https://github.com/kundajelab) -- the lab's own
Terra-style runner over Cromwell on the lab machines, Sherlock, Nautilus and GCP Batch. A step appears here when
it needs to differ from the AnVIL version; everything else is run from `anvil/` unchanged.

| step | why it differs |
|---|---|
| `motif_hit_calling` | one call of the pipeline script covers every lambda and both heads, instead of one call each. The regions of a head are extracted once and reused by all its lambdas, which is most of the work: the AnVIL step runs `extract-regions-bpnet-h5` eight times on two files. The runtime block also carries `runtime_minutes`, which Lab Terra's Sherlock and Nautilus backends read and AnVIL ignores. |

Run a step with the `labterra` CLI rather than through the Terra UI:

```bash
L=/oak/stanford/groups/akundaje/vir/projects/lab_terra/app/bin/labterra
$L upsert-table <workspace> released_experiment <table.tsv>
$L put-config <workspace> labterra/motif_hit_calling/motif_hit_calling.config.json
$L submit <workspace> lab-terra/motif_hit_calling released_experiment <row> --backend Kali --dry-run
```
