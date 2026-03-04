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
    fprintf('  Filtering (%d samples, %.1fs)...\n', n_samples, duration);

    % Apply zero-phase filter
    filtered_data = filtfilt(b, a, raw_data);

    % Estimate transitions
    threshold = median(filtered_data);
    binary = filtered_data > threshold;
    n_transitions = sum(abs(diff(binary)));

    fprintf('  Stats: min=%.4f max=%.4f mean=%.4f std=%.4f transitions=%d\n', ...
        min(raw_data), max(raw_data), mean(raw_data), std(raw_data), n_transitions);

    % Store for summary
    idx = length(summary) + 1;
    summary(idx).rec_id = rec_id;
    summary(idx).n_samples = n_samples;
    summary(idx).duration = duration;
    summary(idx).raw_min = min(raw_data);
    summary(idx).raw_max = max(raw_data);
    summary(idx).raw_mean = mean(raw_data);
    summary(idx).raw_std = std(raw_data);
    summary(idx).n_transitions = n_transitions;

    all_raw{iR} = raw_data;
    all_filt{iR} = filtered_data;

    %% Generate 5-panel figure
    time_full = (0:n_samples-1)' / FS;

    % Decimated for overview
    dec_idx = 1:DECIMATE_FACTOR:n_samples;
    time_dec = time_full(dec_idx);
    raw_dec = raw_data(dec_idx);
    filt_dec = filtered_data(dec_idx);

    % Zoom window (at 70% into recording)
    zoom_samples = round(ZOOM_DURATION * FS);
    zoom_start = min(round(0.7 * n_samples), n_samples - zoom_samples);
    zoom_start = max(1, zoom_start);
    zoom_end = zoom_start + zoom_samples - 1;
    zoom_time = time_full(zoom_start:zoom_end);
    zoom_raw = raw_data(zoom_start:zoom_end);
    zoom_filt = filtered_data(zoom_start:zoom_end);

    f = figure('Visible', 'off', 'Position', [100 100 1600 1200]);

    % Panel 1: Raw overview
    subplot(5,1,1);
    plot(time_dec, raw_dec, 'Color', [0.27 0.51 0.71], 'LineWidth', 0.3);
    title(sprintf('rec%s - Panel 1: Raw Signal Overview (decimated)', rec_id));
    xlabel('Time (s)'); ylabel('Amplitude');
    xlim([0 duration]); grid on;

    % Panel 2: Zoomed raw
    subplot(5,1,2);
    plot(zoom_time, zoom_raw, 'Color', [0.27 0.51 0.71], 'LineWidth', 0.5);
    title(sprintf('Panel 2: Raw Signal Zoomed (%.2f - %.2f s)', zoom_time(1), zoom_time(end)));
    xlabel('Time (s)'); ylabel('Amplitude'); grid on;

    % Panel 3: Filtered overview
    subplot(5,1,3);
    plot(time_dec, filt_dec, 'Color', [1 0.55 0], 'LineWidth', 0.3);
    title(sprintf('Panel 3: Filtered Signal Overview (Butterworth LP, cutoff=%g Hz, order=%d)', ...
        LOWPASS_CUTOFF, FILTER_ORDER));
    xlabel('Time (s)'); ylabel('Amplitude');
    xlim([0 duration]); grid on;

    % Panel 4: Zoomed filtered
    subplot(5,1,4);
    plot(zoom_time, zoom_filt, 'Color', [1 0.55 0], 'LineWidth', 0.5);
    title(sprintf('Panel 4: Filtered Signal Zoomed (%.2f - %.2f s)', zoom_time(1), zoom_time(end)));
    xlabel('Time (s)'); ylabel('Amplitude'); grid on;

    % Panel 5: Histogram
    subplot(5,1,5);
    histogram(filtered_data(1:10:end), 200, 'FaceColor', [1 0.55 0], ...
        'EdgeColor', 'none', 'Normalization', 'pdf', 'FaceAlpha', 0.7);
    hold on;
    med_val = median(filtered_data);
    yl = ylim;
    plot([med_val med_val], yl, 'r--', 'LineWidth', 1.5);
    title('Panel 5: Histogram of Filtered Signal Values');
    xlabel('Amplitude'); ylabel('Density');
    legend(sprintf('Median = %.4f', med_val)); grid on;
    hold off;

    sgtitle(sprintf('Display (Photodiode) Analysis - rec%s\nDuration: %.1fs | %d samples | fs=%d Hz', ...
        rec_id, duration, n_samples, FS), 'FontSize', 14, 'FontWeight', 'bold');

    out_path = fullfile(OUTPUT_DIR, sprintf('rec%s_display_analysis.png', rec_id));
    saveas(f, out_path);
    close(f);
    fprintf('  Saved: %s\n', out_path);
end

%% rec001 transition analysis
if ~isempty(all_filt{1})
    fprintf('\nGenerating rec001 transition analysis...\n');

    raw_data = all_raw{1};
    filtered_data = all_filt{1};
    n_samples = length(raw_data);
    duration = n_samples / FS;

    % Rolling std (1-second window, 75% overlap)
    window_samples = round(1.0 * FS);
    step = round(window_samples / 4);
    n_windows = floor((n_samples - window_samples) / step);
    rolling_std = zeros(n_windows, 1);
    time_centers = zeros(n_windows, 1);
    for i = 1:n_windows
        s = (i-1) * step + 1;
        e = s + window_samples - 1;
        rolling_std(i) = std(filtered_data(s:e));
        time_centers(i) = (s + e) / 2.0 / FS;
    end

    max_std = max(rolling_std);
    thresh = 0.3 * max_std;
    onset_idx = find(rolling_std > thresh, 1, 'first');
    if ~isempty(onset_idx)
        onset_time = time_centers(onset_idx);
    else
        onset_time = 0;
    end

    dec_idx = 1:DECIMATE_FACTOR:n_samples;
    time_dec = (dec_idx - 1)' / FS;
    raw_dec = raw_data(dec_idx);
    filt_dec = filtered_data(dec_idx);

    f = figure('Visible', 'off', 'Position', [100 100 1600 900]);

    % Panel 1: Raw with onset
    subplot(3,1,1);
    plot(time_dec, raw_dec, 'Color', [0.27 0.51 0.71], 'LineWidth', 0.3);
    hold on;
    xline(onset_time, 'r--', 'LineWidth', 2);
    title('Raw Signal with Estimated Functional Onset');
    xlabel('Time (s)'); ylabel('Amplitude');
    xlim([0 duration]);
    legend(sprintf('Estimated onset: %.1f s', onset_time), 'FontSize', 12);
    grid on; hold off;

    % Panel 2: Filtered with onset
    subplot(3,1,2);
    plot(time_dec, filt_dec, 'Color', [1 0.55 0], 'LineWidth', 0.3);
    hold on;
    xline(onset_time, 'r--', 'LineWidth', 2);
    title('Filtered Signal with Estimated Functional Onset');
    xlabel('Time (s)'); ylabel('Amplitude');
    xlim([0 duration]);
    legend(sprintf('Estimated onset: %.1f s', onset_time), 'FontSize', 12);
    grid on; hold off;

    % Panel 3: Rolling std
    subplot(3,1,3);
    plot(time_centers, rolling_std, 'Color', [0 0.5 0], 'LineWidth', 1.0);
    hold on;
    xline(onset_time, 'r--', 'LineWidth', 2);
    yline(thresh, ':', 'Color', [0.5 0.5 0.5], 'LineWidth', 1);
    title('Rolling Standard Deviation (1-second window)');
    xlabel('Time (s)'); ylabel('Std Dev');
    xlim([0 duration]);
    legend(sprintf('Estimated onset: %.1f s', onset_time), ...
        'Threshold (30% of max std)', 'FontSize', 12);
    grid on; hold off;

    sgtitle('rec001 - Transition from Non-Functional to Functional Photodiode', ...
        'FontSize', 14, 'FontWeight', 'bold');

    out_path = fullfile(OUTPUT_DIR, 'rec001_transition_analysis_matlab.png');
    saveas(f, out_path);
    close(f);
    fprintf('  Saved: %s\n', out_path);
    fprintf('  Estimated functional onset in rec001: %.1f s\n', onset_time);
end

%% Print summary
fprintf('\n======================================================================\n');
fprintf('SUMMARY\n');
fprintf('======================================================================\n');
fprintf('%-8s %12s %10s %10s %10s %10s %10s %13s\n', ...
    'Rec', 'Samples', 'Duration', 'Min', 'Max', 'Mean', 'Std', 'Transitions');
fprintf('%s\n', repmat('-', 1, 85));
for i = 1:length(summary)
    fprintf('rec%-5s %12d %9.1fs %10.4f %10.4f %10.4f %10.4f %13d\n', ...
        summary(i).rec_id, summary(i).n_samples, summary(i).duration, ...
        summary(i).raw_min, summary(i).raw_max, summary(i).raw_mean, ...
        summary(i).raw_std, summary(i).n_transitions);
end
fprintf('\nFigures saved to: %s\n', OUTPUT_DIR);
fprintf('Done.\n');
