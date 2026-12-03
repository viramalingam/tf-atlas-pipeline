# The image the Lab Terra step runs. It differs from the anvil image only in the version of Fi-NeMo it carries:
# pinned to a commit, because the hit calls depend on it. `hit_similarity` is defined by the code, so the same
# nominal lambda is a different threshold across versions, and an image tag should name one state of the caller.
#
#   docker build --build-arg FINEMO_COMMIT=<sha> \
#     -t us-central1-docker.pkg.dev/hai-gcp-genomic/lab-terra/motif-hits:finemo-<sha> .
#
# The base installs Fi-NeMo editable from /finemo_gpu, with a .pth pointing at /finemo_gpu/src, so replacing
# that source tree swaps the code without touching the packaging. Two dependencies the base image's 0.30 did
# not have are installed alongside: `jaxtyping`, which the current code imports in data_io, and `numba`, which
# postprocessing's collapse step JIT-compiles with.
FROM vivekramalingam/gcp-motif_hits_v2.3.3

ARG FINEMO_REPO=https://github.com/kundajelab/Fi-NeMo.git
ARG FINEMO_COMMIT=354f370

RUN pip install --no-cache-dir jaxtyping numba

RUN git clone ${FINEMO_REPO} /tmp/Fi-NeMo && \
	cd /tmp/Fi-NeMo && git checkout ${FINEMO_COMMIT} && \
	rm -rf /finemo_gpu/src && cp -r /tmp/Fi-NeMo/src /finemo_gpu/src && \
	cp /tmp/Fi-NeMo/pyproject.toml /finemo_gpu/pyproject.toml && \
	cd /tmp/Fi-NeMo && git rev-parse HEAD > /finemo_gpu/FINEMO_COMMIT && \
	rm -rf /tmp/Fi-NeMo

# the stack adds `--check-every` and `--no-tf32` to call-hits; their presence is the check that the swap took
RUN finemo call-hits --help | grep -q -- --check-every && \
	finemo call-hits --help | grep -q -- --no-tf32 && \
	python -c "import finemo, inspect; from finemo import hitcaller; \
	assert 'check_every' in inspect.signature(hitcaller.fit_contribs).parameters; print('finemo ok', open('/finemo_gpu/FINEMO_COMMIT').read().strip()[:7])"
