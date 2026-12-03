#!/bin/bash

function timestamp {
    # Function to get the current time with the new line character
    # removed 
    
    # current time
    date +"%Y-%m-%d_%H-%M-%S" | tr -d '\n'
}

experiment=$1
counts_modisco_h5=$2
profile_modisco_h5=$3
peaks=$4
counts_shap_h5=$5
profile_shap_h5=$6
chroms_txt=$7
lambdas=$8
cwm_threshold=$9
sqrt_transform=${10}
extract_regions_window=${11}
report_window=${12}
heads=${13}

echo $1 $2 $3 $4 $5 $6 $7 $8 $9 ${10} ${11} ${12} ${13}

# the anvil step calls this script once per head and lambda, so it extracts the same regions eight times. Here
# the whole grid is one call: the regions of a head are extracted once and every lambda of that head reuses
# them. The output directories are named exactly as before, so the tar and everything downstream is unchanged.

# the WDL tars the directories listed here, so the list is built as they are made
hits_dirs=/hits_dirs.txt
: > $hits_dirs

downloads=/downloads
mkdir -p $downloads

# Everything these two print goes to stderr: `resolve` is read through $( ), so a line on stdout would be
# captured as part of the path it returns.
# fetch: a local path is used where it is; an s3:// URI is rewritten to the bucket's public https form, so the
# ENCODE portal's own AWS copies need no AWS client and no credentials; http(s) is downloaded.
function fetch {
    src=$1
    dest=$2
    case "$src" in
        s3://*)
            rest=${src#s3://}
            bucket=${rest%%/*}
            key=${rest#*/}
            echo $( timestamp ): "curl" https://${bucket}.s3.amazonaws.com/${key} "->" $dest >&2
            curl -fsSL -o "$dest" "https://${bucket}.s3.amazonaws.com/${key}" >&2 ;;
        http://*|https://*)
            echo $( timestamp ): "curl" "$src" "->" $dest >&2
            curl -fsSL -o "$dest" "$src" >&2 ;;
        *)
            cp "$src" "$dest" >&2 ;;
    esac
}

# an input is either the file itself or the ENCODE tar that holds it (the portal publishes the contribution
# scores and the TF-MoDISco runs as tars, one per experiment, both heads inside). A tar is fetched and unpacked
# once, however many heads and lambdas read from it.
function resolve {
    src=$1
    pattern=$2
    case "$src" in
        *.tar.gz|*.tar|*.tgz)
            key=$( echo "$src" | md5sum | cut -c1-12 )
            dir=$downloads/$key
            if [ ! -d "$dir" ]; then
                mkdir -p $dir
                fetch "$src" $dir/archive.tar
                tar -xf $dir/archive.tar -C $dir >&2
                rm -f $dir/archive.tar
            fi
            find $dir -name "$pattern" | head -1 ;;
        s3://*|http://*|https://*)
            name=$( basename "${src%%\?*}" )
            [ -f "$downloads/$name" ] || fetch "$src" "$downloads/$name"
            echo "$downloads/$name" ;;
        *)
            echo "$src" ;;
    esac
}

# -C is deprecated in this Fi-NeMo and defaults to None, so an unset chromosome order is simply left out: the
# step then needs no file at all beyond the inputs it fetches itself.
if [ -z "$chroms_txt" ] || [ "$chroms_txt" == "NONE" ]; then
    chrom_opt=""
else
    chrom_opt="-C $( resolve "$chroms_txt" '*' )"
fi

for head in $( echo $heads | tr ',' ' ' )
do
    case $head in
        counts)  modisco_src=$counts_modisco_h5;  shap_src=$counts_shap_h5 ;;
        profile) modisco_src=$profile_modisco_h5; shap_src=$profile_shap_h5 ;;
        *) echo "unknown head $head"; exit 1 ;;
    esac

    echo 'mkdir regions_dir'
    regions_dir=/${experiment}_${head}_regions
    mkdir $regions_dir

    # create the log file
    logfile=$regions_dir/${experiment}_${head}_hit_calling.log
    touch $logfile

    modisco_h5=$( resolve "$modisco_src" "*${head}*fold_mean*.h5" )
    shap_h5=$( resolve "$shap_src" "*${head}*fold_mean*.h5" )
    echo $( timestamp ): "head" $head "modisco" $modisco_h5 "contributions" $shap_h5 | tee -a $logfile

    # the portal's h5 names every pattern after its experiment, which makes a report unreadable and a hit table
    # incomparable with the release's own; map them back to the plain TF-MoDISco names
    names_tsv=${regions_dir}/motif_names.tsv
    ${PYTHON:-python} $( dirname $0 )/motif_names.py ${modisco_h5} > $names_tsv
    if [ -s "$names_tsv" ]; then
        names_opt="-N $names_tsv"
        echo $( timestamp ): "renaming" $( wc -l < $names_tsv ) "patterns to the plain form" | tee -a $logfile
    else
        names_opt=""
    fi

    peaks_file=$( resolve "$peaks" '*.bed*' )

    zcat -f ${peaks_file} > ${regions_dir}/peaks_raw.bed

    # the portal publishes the regions themselves (three columns, already the model's input window), while
    # finemo reads NarrowPeak and centres on peak_start + peak_summit. A summit at the midpoint reproduces the
    # same windows from either file, so both forms can be given.
    ncol=$( head -1 ${regions_dir}/peaks_raw.bed | awk '{print NF}' )
    if [ "$ncol" -lt 10 ]; then
        echo $( timestamp ): "peaks have" $ncol "columns, writing a NarrowPeak with the summit at the midpoint" | tee -a $logfile
        awk 'BEGIN{OFS="\t"} {print $1,$2,$3,".",0,".",0,-1,-1,int(($3-$2)/2)}' ${regions_dir}/peaks_raw.bed > ${regions_dir}/peaks.bed
    else
        cp ${regions_dir}/peaks_raw.bed ${regions_dir}/peaks.bed
    fi

    head -2 ${regions_dir}/peaks.bed

    finemo extract-regions-bpnet-h5 -c ${shap_h5} -o ${regions_dir}/regions_bw.npz -w ${extract_regions_window} -p ${regions_dir}/peaks.bed

    echo $( timestamp ): "finemo extract-regions-bpnet-h5 -c" ${shap_h5} "-o" ${regions_dir}/regions_bw.npz "-w" ${extract_regions_window} "-p" ${regions_dir}/peaks.bed | tee -a $logfile

    for lambda in $( echo $lambdas | tr ',' ' ' )
    do
        lambda_tag=$( echo $lambda | tr '.' 'p' )

        echo 'mkdir project_dir'
        project_dir=/${experiment}_${head}_${lambda_tag}
        mkdir $project_dir

        # create the reference directory
        hits_dir=$project_dir/hits
        echo $( timestamp ): "mkdir" $hits_dir | tee -a $logfile
        mkdir $hits_dir

        cp ${regions_dir}/peaks.bed ${hits_dir}/peaks.bed
        cp ${regions_dir}/regions_bw.npz ${hits_dir}/regions_bw.npz

        if [ "$sqrt_transform" == "True" ]; then
            finemo call-hits -l ${lambda} -r ${hits_dir}/regions_bw.npz -m ${modisco_h5} -p ${hits_dir}/peaks.bed ${chrom_opt} ${names_opt} -o ${hits_dir} -t ${cwm_threshold} --compile --sqrt-transform
            echo $( timestamp ): "finemo call-hits -l" ${lambda} "-r" ${hits_dir}/regions_bw.npz "-m" ${modisco_h5} "-p" ${hits_dir}/peaks.bed ${chrom_opt} ${names_opt} "-o" ${hits_dir} -t ${cwm_threshold} "--compile" "--sqrt-transform" | tee -a $logfile
        else
            finemo call-hits -l ${lambda} -r ${hits_dir}/regions_bw.npz -m ${modisco_h5} -p ${hits_dir}/peaks.bed ${chrom_opt} ${names_opt} -o ${hits_dir} -t ${cwm_threshold} --compile
            echo $( timestamp ): "finemo call-hits -l" ${lambda} "-r" ${hits_dir}/regions_bw.npz "-m" ${modisco_h5} "-p" ${hits_dir}/peaks.bed ${chrom_opt} ${names_opt} "-o" ${hits_dir} -t ${cwm_threshold} "--compile" | tee -a $logfile
        fi
        finemo report -H ${hits_dir}/hits.tsv -r ${hits_dir}/regions_bw.npz -m ${modisco_h5} -p ${hits_dir}/peaks.bed ${names_opt} -o ${hits_dir}/ -t ${cwm_threshold} -W ${report_window}
        echo $( timestamp ): "finemo report -H" ${hits_dir}/hits.tsv "-r" ${hits_dir}/regions_bw.npz "-m" ${modisco_h5} "-p" ${hits_dir}/peaks.bed ${names_opt} "-o" ${hits_dir}/ -t ${cwm_threshold} "-W" ${report_window} | tee -a $logfile

        cp $logfile ${hits_dir}/
        echo ${hits_dir} >> $hits_dirs
    done
done
