export JANA_CALIB_CONTEXT="variation=mc"
if [ "$#" -ne 4 ]; then
    echo "Usage: $0 PARTICLE_TYPE N_EVENTS NJOBS OUTPUT_PATH"
    exit 1
fi

if [[ "$1" == "K+" ]]; then
    GEANT_TYPE=111
    DIR_NAME="particle_gun_kp"
elif [[ "$1" == "K-" ]]; then
    GEANT_TYPE=112
    DIR_NAME="particle_gun_km"
elif [[ "$1" == "Pi+" ]]; then
    GEANT_TYPE=108
    DIR_NAME="particle_gun_pip"
elif [[ "$1" == "Pi-" ]]; then
    GEANT_TYPE=109
    DIR_NAME="particle_gun_pim"
else
    echo "Unknown particle: $1"
    exit 1
fi

EVENTS_PER_JOB=$(( ($2 + $3 - 1) / $3 ))
mkdir -p $4/$DIR_NAME
cat << EOF > "$4/$DIR_NAME/submit.slurm"
#!/bin/bash
#SBATCH --job-name=$DIR_NAME
#SBATCH --output=$4/$DIR_NAME/%a.out
#SBATCH --error=$4/$DIR_NAME/%a.err
#SBATCH --array=0-$(( $3 - 1 ))
#SBATCH --time=04:00:00
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=4G
mkdir -p /tmp/particle_gun_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}
mkdir -p $4/${DIR_NAME}
cat << CIN > "/tmp/particle_gun_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/control.in"
TRIG $EVENTS_PER_JOB
KINE $GEANT_TYPE 3.5. 6.5 180. 1.5 13. 360. 
SCAP 0. 0. 65.
TGTWIDTH 0.5 .5
OUTFILE /tmp/\${SLURM_ARRAY_TASK_ID}/${DIR_NAME}.hddm
RUNG 73082
CKOV 1
LABS 1
CIN
chmod +r "/tmp/particle_gun_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/control.in"
echo "/run/beamOn $EVENTS_PER_JOB" >> "/tmp/particle_gun_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/r.mac"
echo "exit" >> "/tmp/particle_gun_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/r.mac"
chmod +r "/tmp/particle_gun_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/r.mac"
cd /P/stan/scratch/GlueX/gluex_software/
/usr/bin/singularity exec --bind /P/stan/scratch/GlueX/gluex_software/cvmfs/:/cvmfs --bind /P/stan/scratch --bind /P/stan/data --bind /tmp/particle_gun_container/${DIR_NAME}:/tmp --home $HOME:/home/rdube --pwd /home/rdube gluex_devel\:latest /bin/bash -c "
source \$HOME/.bashrc
cd /tmp/\${SLURM_ARRAY_TASK_ID}
export JANA_CALIB_CONTEXT='variation=mc'
hdgeant4 -t4 r.mac
mcsmear -PTHREAD_TIMEOUT=300 -PJANA:MAX_RELAUNCH_THREADS=4 -PNTHREADS=4 ${DIR_NAME}.hddm /P/stan/scratch/GlueX/random_triggers/recon-2019_11-ver01/run073082_random.hddm:1
hd_root ${DIR_NAME}_smeared.hddm -PPLUGINS=danarest,monitoring_hists -PNTHREADS=4 -PTHREAD_TIMEOUT=300 -PJANA:MAX_RELAUNCH_THREADS=4 -PREST:WRITE_DIRC_HITS=1 -PJANA_CALIB_CONTEXT="variation=mc"
mv ${DIR_NAME}.hddm $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}.hddm
mv ${DIR_NAME}_smeared.hddm $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}_smeared.hddm
mv dana_rest.hddm $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}_rest.hddm
mv hd_root.root $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}.root
cd /tmp
rm -rf \${SLURM_ARRAY_TASK_ID} 
"
EOF

sbatch "$4/$DIR_NAME/submit.slurm"
