%% analyze_display.m
% Analyze display (photodiode) data from AlexRig recordings in 260212.
%
% Display data is stored as flat float32 binary files. The signal was 30x
% upsampled from 1000 Hz NIDAQ sampling, giving an effective sample rate of
% 30000 Hz. The photodiode should flip between high and low states when the
% screen changes.
%
% Known issues:
% - rec001: signal was non-functional early on, became partially working later
% - All recs may have high-frequency noise that needs filtering

%% Configuration
DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260212';
OUTPUT_DIR = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/display_analysis';
REC_IDS = {'001','002','003','004','005','006','007'};
FS = 30000;             % effective sample rate in Hz
LOWPASS_CUTOFF = 300;   % Hz
FILTER_ORDER = 4;
ZOOM_DURATION = 2.0;    % seconds
DECIMATE_FACTOR = 100;

if ~exist(OUTPUT_DIR, 'dir')
    mkdir(OUTPUT_DIR);
end

% Design Butterworth lowpass filter
[b, a] = butter(FILTER_ORDER, LOWPASS_CUTOFF / (FS/2), 'low');

fprintf('======================================================================\n');
fprintf('Display (Photodiode) Analysis - AlexRig 260212\n');
fprintf('======================================================================\n');
fprintf('Sample rate: %d Hz\n', FS);
fprintf('Filter: Butterworth LP, cutoff=%g Hz, order=%d\n\n', LOWPASS_CUTOFF, FILTER_ORDER);

% Summary table storage
summary = struct('rec_id', {}, 'n_samples', {}, 'duration', {}, ...
    'raw_min', {}, 'raw_max', {}, 'raw_mean', {}, 'raw_std', {}, 'n_transitions', {});

all_raw = {};
all_filt = {};

for iR = 2:length(REC_IDS)
    rec_id = REC_IDS{iR};
    dat_file = fullfile(DATA_ROOT, rec_id, sprintf('rec%s.display.dat', rec_id));

    if ~exist(dat_file, 'file')
        fprintf('  WARNING: File not found: %s\n', dat_file);
        continue;
    end

    fprintf('\nProcessing rec%s...\n', rec_id);

    % Load raw data (float32)
    fid = fopen(dat_file, 'r');
    raw_data = fread(fid, Inf, 'single');
    fclose(fid);

    n_samples = length(raw_data);
    duration = n_samples / FS;
    histogram(raw_data)
    % peak in histogram close to zero
    % threshold = 0.2

    raw_data_below_thresh = raw_data<0.2;

end