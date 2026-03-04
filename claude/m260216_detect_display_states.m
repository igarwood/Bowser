function detect_display_states(day)
% detect_display_states  Detect high/low display states from photodiode signal.
%
% detect_display_states(day)
%
% Strategy:
%   1. Threshold the raw signal at 0.2V
%   2. Find contiguous above-threshold episodes
%   3. Long episodes = real "high" states
%   4. Short episodes = noise blips during "low" states
%
% The gap between consecutive high states defines a "low" state.

%% Configuration
global MONKEYDIR
data_root = fullfile(MONKEYDIR, day);
fs = 30000;
threshold = 0.2;                % volts
min_high_duration_ms = 10;      % minimum duration (ms) to accept as a real high state
min_low_duration_ms = 10;       % minimum duration (ms) to accept as a real low state
rec_ids = dayrecs(day);

for iR = 1:length(rec_ids)
    rec_id = rec_ids{iR};
    dat_file = fullfile(data_root, rec_id, sprintf('rec%s.display.dat', rec_id));

    if ~exist(dat_file, 'file')
        fprintf('WARNING: %s not found, skipping\n', dat_file);
        continue;
    end

    fprintf('\n================================================================\n');
    fprintf('rec%s\n', rec_id);
    fprintf('================================================================\n');

    fid = fopen(dat_file, 'r');
    raw = fread(fid, Inf, 'single');
    fclose(fid);

    n_samples = length(raw);
    duration_s = n_samples / fs;
    fprintf('  %d samples, %.1f s\n', n_samples, duration_s);

    %% Step 1: threshold
    above = raw > threshold;

    %% Step 2: find contiguous above-threshold episodes
    d = diff(above);
    rising = find(d == 1) + 1;
    falling = find(d == -1);

    % Handle edge cases (signal starts or ends above threshold)
    if above(1)
        rising = [1; rising];
    end
    if above(end)
        falling = [falling; n_samples];
    end

    n_episodes = min(length(rising), length(falling));
    rising = rising(1:n_episodes);
    falling = falling(1:n_episodes);
    episode_durations_ms = (falling - rising) / fs * 1000;

    fprintf('  Total above-threshold episodes: %d\n', n_episodes);

    %% Step 3: duration histogram
    fprintf('\n  Episode duration distribution:\n');
    edges_ms = [0 1 2 5 10 20 50 100 200 500 1000 5000 Inf];
    counts = histcounts(episode_durations_ms, edges_ms);
    for i = 1:length(counts)
        if edges_ms(i+1) == Inf
            fprintf('    >%g ms: %d\n', edges_ms(i), counts(i));
        else
            fprintf('    %g-%g ms: %d\n', edges_ms(i), edges_ms(i+1), counts(i));
        end
    end

    %% Step 4: accept only long episodes as real high states
    is_real_high = episode_durations_ms >= min_high_duration_ms;

    high_starts = rising(is_real_high);
    high_ends = falling(is_real_high);
    high_durations_ms = episode_durations_ms(is_real_high);

    fprintf('\n  Real high states (>=%g ms): %d\n', min_high_duration_ms, length(high_starts));
    if ~isempty(high_durations_ms)
        fprintf('    Mean duration: %.1f ms\n', mean(high_durations_ms));
        fprintf('    Median duration: %.1f ms\n', median(high_durations_ms));
        fprintf('    Min duration: %.1f ms\n', min(high_durations_ms));
        fprintf('    Max duration: %.1f ms\n', max(high_durations_ms));
        first_high_min = high_starts(1) / fs / 60;
        last_high_min = high_ends(end) / fs / 60;
        fprintf('    Active range: %.1f - %.1f min (of %.1f min total)\n', ...
            first_high_min, last_high_min, duration_s / 60);
    end

    %% Derive low states (gaps between consecutive high states)
    if length(high_starts) > 1
        low_starts = high_ends(1:end-1);
        low_ends = high_starts(2:end);
        low_durations_ms = (low_ends - low_starts) / fs * 1000;

        fprintf('\n  All gaps between high states: %d\n', length(low_starts));

        is_real_low = low_durations_ms >= min_low_duration_ms;
        low_starts = low_starts(is_real_low);
        low_ends = low_ends(is_real_low);
        low_durations_ms = low_durations_ms(is_real_low);

        fprintf('  Real low states (>=%g ms): %d\n', min_low_duration_ms, length(low_starts));
        if ~isempty(low_durations_ms)
            fprintf('    Mean duration: %.1f ms\n', mean(low_durations_ms));
            fprintf('    Median duration: %.1f ms\n', median(low_durations_ms));
            fprintf('    Min duration: %.1f ms\n', min(low_durations_ms));
            fprintf('    Max duration: %.1f ms\n', max(low_durations_ms));
        end
    end

    %% Build corrected display signal (0 = low, 1 = high)
    display_corrected = zeros(n_samples, 1, 'single');
    for i = 1:length(high_starts)
        display_corrected(high_starts(i):high_ends(i)) = 1;
    end

    % Save as flat float32 binary (same format as original .display.dat)
    out_file = fullfile(data_root, rec_id, sprintf('rec%s.display_corrected.dat', rec_id));
    fid_out = fopen(out_file, 'w');
    fwrite(fid_out, display_corrected, 'single');
    fclose(fid_out);
    fprintf('\n  Saved %s\n', out_file);

    %% Plot 20 seconds around a successful trial
    t = (0:n_samples-1)' / fs;

    events_file = fullfile(data_root, rec_id, sprintf('rec%s.Events.mat', rec_id));
    if exist(events_file, 'file')
        load(events_file, 'Events');
        success_idx = find(Events.Success == 1 & ~isnan(Events.StartAq));
        if ~isempty(success_idx)
            mid_success = success_idx(round(length(success_idx) / 2));
            trial_time_ms = Events.StartAq(mid_success);
            trial_sample = round(trial_time_ms / 1000 * fs);
            plot_start = max(1, trial_sample - 10 * fs);
            plot_end = min(plot_start + 20 * fs - 1, n_samples);
            fprintf('\n  Plotting around successful trial %d (StartAq = %.1f s)\n', ...
                Events.Trial(mid_success), trial_time_ms / 1000);
        else
            % Fallback: first high state
            plot_start = max(1, high_starts(1));
            plot_end = min(plot_start + 20 * fs - 1, n_samples);
            fprintf('\n  No successful trials, plotting from first high state\n');
        end
    else
        plot_start = max(1, high_starts(1));
        plot_end = min(plot_start + 20 * fs - 1, n_samples);
        fprintf('\n  No Events.mat, plotting from first high state\n');
    end
    plot_idx = plot_start:plot_end;

    f = figure('Visible', 'on', 'Position', [100 100 1600 1000]);

    % Panel 1: raw signal with threshold
    subplot(3,1,1);
    plot(t(plot_idx), raw(plot_idx), 'LineWidth', 0.2, 'Color', [0.27 0.51 0.71]);
    hold on;
    yline(threshold, 'r--', 'LineWidth', 1.5);
    title(sprintf('rec%s - Raw signal (20s around successful trial) with %.1fV threshold', rec_id, threshold));
    ylabel('V'); xlabel('Time (s)'); grid on; hold off;

    % Panel 2: detected high states overlaid
    subplot(3,1,2);
    plot(t(plot_idx), raw(plot_idx), 'LineWidth', 0.2, 'Color', [0.7 0.7 0.7]);
    hold on;
    for i = 1:length(high_starts)
        hs = high_starts(i);
        he = high_ends(i);
        if hs > plot_end, break; end
        if he < plot_start, continue; end
        hs = max(hs, plot_start);
        he = min(he, plot_end);
        patch([t(hs) t(he) t(he) t(hs)], [-5 -5 12 12], ...
            [0.27 0.71 0.27], 'FaceAlpha', 0.3, 'EdgeColor', 'none');
    end
    plot(t(plot_idx), raw(plot_idx), 'LineWidth', 0.2, 'Color', [0.27 0.51 0.71]);
    title(sprintf('Detected high states (green shading, min %g ms) - %d total in recording', ...
        min_high_duration_ms, length(high_starts)));
    ylabel('V'); xlabel('Time (s)'); grid on; hold off;

    % Panel 3: episode duration histogram
    subplot(3,1,3);
    histogram(episode_durations_ms, 200, 'FaceColor', [0.27 0.51 0.71], 'EdgeColor', 'none');
    hold on;
    xline(min_high_duration_ms, 'r--', 'LineWidth', 2);
    set(gca, 'XScale', 'log');
    title('Above-threshold episode durations (log scale)');
    xlabel('Duration (ms)'); ylabel('Count');
    legend(sprintf('Min high duration = %g ms', min_high_duration_ms));
    grid on; hold off;

    sgtitle(sprintf('Display State Detection - rec%s | threshold=%.1fV | min high=%gms', ...
        rec_id, threshold, min_high_duration_ms), 'FontSize', 14, 'FontWeight', 'bold');

    drawnow;
end

fprintf('\nDone.\n');
end
