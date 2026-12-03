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

# the WDL tars the directories listed here, so the list is built as they are made
hits_dirs=/hits_dirs.txt
: > $hits_dirs

# the anvil step calls this script once per head and lambda, so it extracts the same regions eight times. Here
# the whole grid is one call: the regions of a head are extracted once and every lambda of that head reuses
# them. The output directories are named exactly as before, so the tar and everything downstream is unchanged.

for head in $( echo $heads | tr ',' ' ' )
do
    case $head in
        counts)  modisco_h5=$counts_modisco_h5;  shap_h5=$counts_shap_h5 ;;
        profile) modisco_h5=$profile_modisco_h5; shap_h5=$profile_shap_h5 ;;
        *) echo "unknown head $head"; exit 1 ;;
    esac

    echo 'mkdir regions_dir'
    regions_dir=/${experiment}_${head}_regions
    mkdir $regions_dir

    # create the log file
    logfile=$regions_dir/${experiment}_${head}_hit_calling.log
    touch $logfile

    echo $( timestamp ): "zcat" ${peaks} ">" ${regions_dir}/peaks.bed | tee -a $logfile

    zcat ${peaks} > ${regions_dir}/peaks.bed

    zcat ${peaks} | head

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
            finemo call-hits -l ${lambda} -r ${hits_dir}/regions_bw.npz -m ${modisco_h5} -p ${hits_dir}/peaks.bed -C ${chroms_txt} -o ${hits_dir} -t ${cwm_threshold} --compile --sqrt-transform
            echo $( timestamp ): "finemo call-hits -l" ${lambda} "-r" ${hits_dir}/regions_bw.npz "-m" ${modisco_h5} "-p" ${hits_dir}/peaks.bed "-C" ${chroms_txt} "-o" ${hits_dir} -t ${cwm_threshold} "--compile" "--sqrt-transform" | tee -a $logfile
        else
            finemo call-hits -l ${lambda} -r ${hits_dir}/regions_bw.npz -m ${modisco_h5} -p ${hits_dir}/peaks.bed -C ${chroms_txt} -o ${hits_dir} -t ${cwm_threshold} --compile
            echo $( timestamp ): "finemo call-hits -l" ${lambda} "-r" ${hits_dir}/regions_bw.npz "-m" ${modisco_h5} "-p" ${hits_dir}/peaks.bed "-C" ${chroms_txt} "-o" ${hits_dir} -t ${cwm_threshold} "--compile" | tee -a $logfile
        fi
        finemo report -H ${hits_dir}/hits.tsv -r ${hits_dir}/regions_bw.npz -m ${modisco_h5} -p ${hits_dir}/peaks.bed -o ${hits_dir}/ -t ${cwm_threshold} -W ${report_window}
        echo $( timestamp ): "finemo report -H" ${hits_dir}/hits.tsv "-r" ${hits_dir}/regions_bw.npz "-m" ${modisco_h5} "-p" ${hits_dir}/peaks.bed "-o" ${hits_dir}/ -t ${cwm_threshold} "-W" ${report_window} | tee -a $logfile

        cp $logfile ${hits_dir}/
        echo ${hits_dir} >> $hits_dirs
    done
done
