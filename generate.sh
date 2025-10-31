export JANA_CALIB_CONTEXT="variation=mc"
if [ "$#" -ne 4 ]; then
    echo "Usage: $0 PARTICLE_TYPE N_EVENTS NJOBS OUTPUT_PATH"
    exit 1
fi

if [[ "$1" == "phi" ]]; then
    t_slope=4.4
    parent_id=62
    parent_mass=1.019461
    child_mass=0.493677
    child_id1=11
    child_id2=12
    width=0.004266
    DIR_NAME="phi"
elif [[ "$1" == "rho" ]]; then
    t_slope=6
    parent_id=57
    parent_mass=0.77526
    child_mass=0.13957039
    child_id1=8
    child_id2=9
    width=0.1517
    DIR_NAME="rho"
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
mkdir -p /tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}
mkdir -p $4/${DIR_NAME}
cat << CFG > "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/genr8.cfg"
% beamp.x beamp.y beamp.z beamMass (old style mono-energetic)
 0 0 8.7 0
% targetp.x targetp.y targetp.z targetMass
0 0 0 0.938272
% t-channelSlope
      ${t_slope}
% number of particles needed to describe the isobar decay of X
4
%
% particle# 0&1 are always the X&Y
%part#  chld1#  chld2#  parent# Id     nchild   mass    width   charge  flag
% baryon (Y) decay
 0       *      *       *       14       0      0.938272   0.0           +1                                                            11
% meson (X) decay
 1       2      3       *       ${parent_id}       2      ${parent_mass}    ${width}      0                                                            00
 2       *      *       1       ${child_id1}       0      ${child_mass}    0.0          +1                                                            11
 3       *      *       1       ${child_id2}       0      ${child_mass}    0.0          -1                                                            11
!EOI
CFG
cat << CFG >  "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/control.in"
INFILE 'genr8.hddm'
TRIG ${EVENTS_PER_JOB}
RUNG 73082
OUTFILE '${DIR_NAME}.hddm'
SCAP 0. 0. 65.
TGTWIDTH 0.5 .5
CKOV 1
LABS 1
END
CFG

chmod +r "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/genr8.cfg"
chmod +r "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/control.in"
echo "/run/beamOn $EVENTS_PER_JOB" >> "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/r.mac"
echo "exit" >> "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/r.mac"
chmod +r "/tmp/genr8_container/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}/r.mac"
cd /P/stan/scratch/GlueX/gluex_software/
/usr/bin/singularity exec --bind /P/stan/scratch/GlueX/gluex_software/cvmfs/:/cvmfs --bind /P/stan/scratch --bind /P/stan/data --bind /tmp/genr8_container/${DIR_NAME}:/tmp --home $HOME:/home/rdube --pwd /home/rdube gluex_devel\:latest /bin/bash -c "
source \$HOME/.bashrc
cd /tmp/\${SLURM_ARRAY_TASK_ID}
export JANA_CALIB_CONTEXT='variation=mc'
genr8 -M${EVENTS_PER_JOB} -r73082 -Agenr8.ascii < genr8.cfg
genr8_2_hddm -r73082 genr8.ascii
hdgeant4 -t4 r.mac
mcsmear -PTHREAD_TIMEOUT=300 -PJANA:MAX_RELAUNCH_THREADS=4 -PNTHREADS=4 ${DIR_NAME}.hddm /P/stan/scratch/GlueX/random_triggers/recon-2019_11-ver01/run073082_random.hddm:1
hd_root ${DIR_NAME}_smeared.hddm -PPLUGINS=danarest,monitoring_hists -PNTHREADS=4 -PTHREAD_TIMEOUT=300 -PJANA:MAX_RELAUNCH_THREADS=4 -PREST:WRITE_DIRC_HITS=1 -PJANA_CALIB_CONTEXT="variation=mc"
hd_root -PPLUGINS=ReactionFilter -PReaction1=1_14__8_9_14 -PReaction1:Flags=T0 -PReaction2=1_14__11_12_14 -PReaction2:Flags=T0 dana_rest.hddm
cp ../\${SLURM_ARRAY_TASK_ID} $4/${DIR_NAME}/\${SLURM_ARRAY_TASK_ID}
mv ${DIR_NAME}.hddm $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}.hddm
mv ${DIR_NAME}_smeared.hddm $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}_smeared.hddm
mv dana_rest.hddm $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}_rest.hddm
mv hd_root.root $4/${DIR_NAME}/${DIR_NAME}_\${SLURM_ARRAY_TASK_ID}.root
cd /tmp
rm -rf \${SLURM_ARRAY_TASK_ID} 
"
EOF

sbatch "$4/$DIR_NAME/submit.slurm"
