# The image the Lab Terra step runs. It differs from anvil/motif_hit_calling/docker only in the version of
# Fi-NeMo it installs: pinned to a commit, because the hit calls depend on it. `hit_similarity` is defined by
# the code, so the same nominal lambda is a different threshold across versions, and an image tag should name
# exactly one state of the caller.
FROM vivekramalingam/gcp-motif_hits_v2.3.3

ARG FINEMO_REPO=https://github.com/kundajelab/Fi-NeMo.git
ARG FINEMO_COMMIT=354f370

RUN pip uninstall -y finemo finemo-gpu || true
RUN git clone ${FINEMO_REPO} /opt/Fi-NeMo && \
	cd /opt/Fi-NeMo && git checkout ${FINEMO_COMMIT} && pip install --no-cache-dir .

RUN finemo --help > /dev/null && python -c "import finemo; print('finemo ok')"
