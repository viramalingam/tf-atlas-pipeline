version 1.0
task run_motif_hit_calling {
	input {
		String experiment
		String counts_modisco_h5
		String profile_modisco_h5
		String peaks
		String counts_shap_h5
		String profile_shap_h5
		String chroms_txt
		String? lambdas
		String? heads
		Float? cwm_threshold
		Int? extract_regions_window
		Int? report_window
		String? gpuType
		String? sqrt_transform
	}
	command {
		#create data directories and download scripts
		cd /; mkdir my_scripts
		cd /my_scripts
		git clone --depth 1 --branch main https://github.com/viramalingam/tf-atlas-pipeline.git
		chmod -R 777 tf-atlas-pipeline
		cd tf-atlas-pipeline/labterra/motif_hit_calling/
		
		##motif_hit_calling
		
		echo "/my_scripts/tf-atlas-pipeline/labterra/motif_hit_calling/motif_hit_calling.sh" ${experiment} ${counts_modisco_h5} ${profile_modisco_h5} ${peaks} ${counts_shap_h5} ${profile_shap_h5} ${chroms_txt} ${lambdas} ${cwm_threshold} ${sqrt_transform} ${extract_regions_window} ${report_window} ${heads}
		/my_scripts/tf-atlas-pipeline/labterra/motif_hit_calling/motif_hit_calling.sh ${experiment} ${counts_modisco_h5} ${profile_modisco_h5} ${peaks} ${counts_shap_h5} ${profile_shap_h5} ${chroms_txt} ${lambdas} ${cwm_threshold} ${sqrt_transform} ${extract_regions_window} ${report_window} ${heads}
		
		echo "copying all files to cromwell_root folder"
		
		tar -cf /cromwell_root/motif_hits.tar -T /hits_dirs.txt
	}
	
	output {
		File motif_hits_tar = "motif_hits.tar"
	
	}
	runtime {
		docker: 'us-central1-docker.pkg.dev/hai-gcp-genomic/lab-terra/motif-hits:finemo-354f370'
		memory: "16 GB"
		cpu: 4
		bootDiskSizeGb: 50
		disks: "local-disk 100 HDD"
		gpuCount: 1
		gpuType: "nvidia-tesla-" + gpuType
		zones: "us-west4-a us-west4-b us-west4-c"
		nvidiaDriverVersion: "535.161.08"
		runtime_minutes: 360
		maxRetries: 1
	}
}
workflow motif_hit_calling {
	input {
		String experiment
		String counts_modisco_h5
		String profile_modisco_h5
		String peaks
		String counts_shap_h5
		String profile_shap_h5
		String chroms_txt="NONE"
		String? lambdas="0.5,0.6,0.7,0.8,0.9"
		String? heads="counts,profile"
		Float? cwm_threshold=0.3
		Int? extract_regions_window=1000
		Int? report_window=400
		String? gpuType="p4"
		String? sqrt_transform="False"
	}
	call run_motif_hit_calling {
		input:
			experiment=experiment,
			counts_modisco_h5=counts_modisco_h5,
			profile_modisco_h5=profile_modisco_h5,
			peaks=peaks,
			counts_shap_h5=counts_shap_h5,
			profile_shap_h5=profile_shap_h5,
			chroms_txt=chroms_txt,
			lambdas=lambdas,
			heads=heads,
			cwm_threshold=cwm_threshold,
			extract_regions_window=extract_regions_window,
			report_window=report_window,
			gpuType=gpuType,
			sqrt_transform=sqrt_transform
	}
	output {
		File motif_hits_tar = run_motif_hit_calling.motif_hits_tar
	}
}
