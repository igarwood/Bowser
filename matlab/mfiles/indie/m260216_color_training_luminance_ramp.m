%% m260216_behavior.m
% Analyze simple_touch_and_look_task performance from 260211.
% Bins trials by angular separation (touch-look) and look target luminance.

%% Setup
addpath(genpath('/mnt/pesaranlab/matlab/Monkeys'));
Bowser_Behavior_AlexRig;
global MONKEYDIR

day = '260220';
load(fullfile(MONKEYDIR, day, 'mat', 'AllTrials.mat'), 'AllTrials');

%% Filter to simple_touch_and_look_task
task_mask = strcmp({AllTrials.PyTaskType}, 'simple_touch_and_look_task');
alltrials_idx = find(task_mask);  % index into AllTrials
T = AllTrials(task_mask);
nTrials = length(T);
fprintf('simple_touch_and_look_task: %d trials\n', nTrials);

%% Extract variables from TargetValues
touch_angle = nan(nTrials, 1);
look_angle = nan(nTrials, 1);
touch_radius = nan(nTrials, 1);
look_radius = nan(nTrials, 1);
look_lum = nan(nTrials, 1);
success = nan(nTrials, 1);

for i = 1:nTrials
    tv = T(i).TargetValues{1};
    for j = 1:length(tv)
        if strcmp(tv(j).name, 'touch')
            touch_angle(i) = tv(j).angle;
            touch_radius(i) = tv(j).radius;
        elseif strcmp(tv(j).name, 'look')
            look_angle(i) = tv(j).angle;
            look_radius(i) = tv(j).radius;
            look_lum(i) = tv(j).on_luminance;
        end
    end
    success(i) = T(i).Success;
end

% Angular separation between touch and look targets
sep = abs(touch_angle - look_angle);
sep(sep > 180) = 360 - sep(sep > 180);

%% Define bins: relative horizontal position of look vs touch target
touch_x = touch_radius .* cosd(touch_angle);
look_x = look_radius .* cosd(look_angle);
dx = look_x - touch_x;  % positive = look is to the right of touch

bin_idx = nan(nTrials, 1);
bin_idx(dx > 0) = 1;   % touch left of look
bin_idx(dx <= 0) = 2;  % look left of touch
bin_labels = {'Touch left of look', 'Look left of touch'};
nBins = length(bin_labels);

for b = 1:nBins
    fprintf('  %s: %d trials\n', bin_labels{b}, sum(bin_idx == b));
end

unique_lums = sort(unique(look_lum));
nLums = length(unique_lums);
fprintf('Look luminances: %s\n', mat2str(unique_lums', 2));

%% Compute success rate by bin x luminance
perf = nan(nBins, nLums);
counts = zeros(nBins, nLums);

for b = 1:nBins
    for l = 1:nLums
        mask = bin_idx == b & look_lum == unique_lums(l);
        counts(b, l) = sum(mask);
        if counts(b, l) > 0
            perf(b, l) = mean(success(mask));
        end
    end
end

%% Plot 1: Success rate vs look luminance, split by angle bin
figure('Position', [100 100 900 500]);

colors = lines(nBins);
hold on;
for b = 1:nBins
    valid = counts(b, :) > 0;
    if any(valid)
        plot(unique_lums(valid), perf(b, valid) * 100, 'o-', ...
            'Color', colors(b, :), 'LineWidth', 2, 'MarkerSize', 8, ...
            'MarkerFaceColor', colors(b, :), ...
            'DisplayName', sprintf('%s (n=%d)', bin_labels{b}, sum(bin_idx == b)));
    end
end
hold off;
xlabel('Look target luminance');
ylabel('Success rate (%)');
title([day,' simple\_touch\_and\_look\_task: Performance vs Look Luminance']);
legend('Location', 'best');
ylim([0 100]);
grid on;

%% Plot 2: Running success rate over time, split by angle bin
figure('Position', [100 100 1200 400 * nBins]);

win = 20;  % sliding window size

for b = 1:nBins
    subplot(nBins, 1, b);
    mask_b = bin_idx == b;
    idx_b = find(mask_b);

    if length(idx_b) < win
        title(sprintf('%s - too few trials (%d)', bin_labels{b}, length(idx_b)));
        continue;
    end

    % Running success rate
    succ_b = success(idx_b);
    run_rate = movmean(succ_b, win) * 100;

    % Color by look luminance
    lum_b = look_lum(idx_b);

    % Use AllTrials index as x-axis
    trial_x = alltrials_idx(idx_b);

    hold on;
    scatter(trial_x, run_rate, 20, lum_b, 'filled');
    plot(trial_x, run_rate, 'k-', 'LineWidth', 0.5, 'HandleVisibility', 'off');
    hold off;

    colormap(gca, hot);
    caxis([min(unique_lums) max(unique_lums)]);
    cb = colorbar;
    cb.Label.String = 'Look luminance';

    ylabel('Success rate (%)');
    ylim([0 100]);
    grid on;
    title(sprintf('%s (n=%d, %d-trial sliding window)', bin_labels{b}, length(idx_b), win));
end
xlabel('AllTrials index');
sgtitle('260211 simple\_touch\_and\_look\_task: Performance over time', ...
    'FontSize', 14, 'FontWeight', 'bold');

%% Plot 3: Success rate heatmap (angle bin x luminance)
figure('Position', [100 100 700 400]);

imagesc(unique_lums, 1:nBins, perf * 100);
set(gca, 'YTick', 1:nBins, 'YTickLabel', bin_labels);
xlabel('Look target luminance');
ylabel('Angular separation');
title('260211 simple\_touch\_and\_look\_task: Success rate (%)');
colorbar;
colormap(parula);
caxis([0 100]);

% Overlay text with count and rate
for b = 1:nBins
    for l = 1:nLums
        if counts(b, l) > 0
            text(unique_lums(l), b, sprintf('%.0f%%\nn=%d', perf(b,l)*100, counts(b,l)), ...
                'HorizontalAlignment', 'center', 'FontSize', 9);
        end
    end
end

%% Trial duration analysis: identify no-engagement trials
% End already has StartOn subtracted, so End = trial duration in ms
trial_dur = nan(nTrials, 1);
for i = 1:nTrials
    trial_dur(i) = T(i).End;
end

figure('Position', [100 100 1200 800]);

% Panel 1: Duration histogram split by success/fail
subplot(2,2,1);
dur_success = trial_dur(success == 1);
dur_fail = trial_dur(success == 0);
edges_ms = 0:100:6000;
histogram(dur_success, edges_ms, 'FaceColor', 'b', 'FaceAlpha', 0.5, 'EdgeColor', 'none');
hold on;
histogram(dur_fail, edges_ms, 'FaceColor', 'r', 'FaceAlpha', 0.5, 'EdgeColor', 'none');
hold off;
xlabel('Trial duration (ms)');
ylabel('Count');
legend('Success', 'Fail');
title('Trial duration distribution');
grid on;

% Panel 2: Duration over time (colored by success)
subplot(2,2,2);
hold on;
succ_mask = success == 1;
fail_mask = success == 0;
scatter(alltrials_idx(succ_mask), trial_dur(succ_mask), 10, 'b', 'filled', 'MarkerFaceAlpha', 0.4);
scatter(alltrials_idx(fail_mask), trial_dur(fail_mask), 10, 'r', 'filled', 'MarkerFaceAlpha', 0.4);
hold off;
xlabel('AllTrials index');
ylabel('Trial duration (ms)');
legend('Success', 'Fail');
title('Trial duration over time');
grid on;

% Panel 3: Zoom on fail trials to see bimodal split
subplot(2,2,3);
histogram(dur_fail, 0:100:6000, 'FaceColor', 'r', 'FaceAlpha', 0.7, 'EdgeColor', 'none');
xlabel('Trial duration (ms)');
ylabel('Count');
title('Failed trials only');
grid on;

% Suggest a threshold: gap between engaged failures and timeout failures
% Engaged failures are short (< ~2000ms), timeouts are long (> ~2000ms)
dur_thresh_hi = 2000;  % ms - timeout / no engagement
dur_thresh_lo = 100;   % ms - too fast to be a real reaction
xline(dur_thresh_hi, 'k--', 'LineWidth', 2);
xline(dur_thresh_lo, 'k--', 'LineWidth', 2);
legend('Fail trials', sprintf('Thresholds = %d / %d ms', dur_thresh_lo, dur_thresh_hi));

% Panel 4: Show what filtering does to success rate by luminance
subplot(2,2,4);
engaged = trial_dur >= dur_thresh_lo & trial_dur < dur_thresh_hi;
fprintf('\n--- Engagement filter (%d < duration < %d ms) ---\n', dur_thresh_lo, dur_thresh_hi);
fprintf('  Total: %d -> %d trials (removed %d)\n', nTrials, sum(engaged), sum(~engaged));
fprintf('  Success: %.1f%% -> %.1f%%\n', mean(success)*100, mean(success(engaged))*100);

colors_filt = lines(nBins);
hold on;
for b = 1:nBins
    valid_orig = counts(b, :) > 0;
    if any(valid_orig)
        plot(unique_lums(valid_orig), perf(b, valid_orig) * 100, 'o--', ...
            'Color', [colors_filt(b,:) 0.4], 'LineWidth', 1, 'MarkerSize', 6, ...
            'HandleVisibility', 'off');
    end
    % Filtered performance
    perf_filt = nan(1, nLums);
    for l = 1:nLums
        mask = bin_idx == b & look_lum == unique_lums(l) & engaged;
        if sum(mask) > 0
            perf_filt(l) = mean(success(mask));
        end
    end
    valid_filt = ~isnan(perf_filt);
    if any(valid_filt)
        plot(unique_lums(valid_filt), perf_filt(valid_filt) * 100, 'o-', ...
            'Color', colors_filt(b,:), 'LineWidth', 2, 'MarkerSize', 8, ...
            'MarkerFaceColor', colors_filt(b,:), ...
            'DisplayName', sprintf('%s (n=%d)', bin_labels{b}, sum(bin_idx == b & engaged)));
    end
end
hold off;
xlabel('Look target luminance');
ylabel('Success rate (%)');
title(sprintf('Filtered (%d < dur < %d ms) vs unfiltered (dashed)', dur_thresh_lo, dur_thresh_hi));
legend('Location', 'best');
ylim([0 100]);
grid on;

sgtitle([day,' simple\_touch\_and\_look\_task: Trial duration & engagement'], ...
    'FontSize', 14, 'FontWeight', 'bold');

%% Plot 5: Running success rate over time (filtered)
figure('Position', [100 100 1200 400 * nBins]);

for b = 1:nBins
    subplot(nBins, 1, b);
    mask_b = bin_idx == b & engaged;
    idx_b = find(mask_b);

    if length(idx_b) < win
        title(sprintf('%s - too few trials (%d)', bin_labels{b}, length(idx_b)));
        continue;
    end

    succ_b = success(idx_b);
    run_rate = movmean(succ_b, win) * 100;
    lum_b = look_lum(idx_b);
    trial_x = alltrials_idx(idx_b);

    hold on;
    scatter(trial_x, run_rate, 20, lum_b, 'filled');
    plot(trial_x, run_rate, 'k-', 'LineWidth', 0.5, 'HandleVisibility', 'off');
    hold off;

    colormap(gca, hot);
    caxis([min(unique_lums) max(unique_lums)]);
    cb = colorbar;
    cb.Label.String = 'Look luminance';

    ylabel('Success rate (%)');
    ylim([0 100]);
    grid on;
    title(sprintf('%s (n=%d, %d-trial sliding window)', bin_labels{b}, length(idx_b), win));
end
xlabel('AllTrials index');
sgtitle(sprintf([day,' simple\\_touch\\_and\\_look\\_task: Performance over time (filtered %d < dur < %d ms)'], ...
    dur_thresh_lo, dur_thresh_hi), 'FontSize', 14, 'FontWeight', 'bold');
