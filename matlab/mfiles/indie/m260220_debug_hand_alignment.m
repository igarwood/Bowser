% debug_hand_alignment_260220.m
%
% Debug hand/event alignment for 260220 rec003.
%
% Strategy:
%   1. Detect hand reach onsets from hnd.dat (zero -> nonzero transitions).
%   2. Match each detected onset to the nearest Events.ReachStart.
%   3. Compute the distribution of offsets.
%   4. Print w_drift_ros clock alignment info.
%   5. Produce a zoomed single-trial plot and an offset histogram.

REC_DIR  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220/003';
OUT_ZOOM = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/debug_hand_alignment_zoom_matlab.png';
OUT_HIST = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/debug_hand_alignment_hist_matlab.png';

% ── Load data ────────────────────────────────────────────────────────────────
ev_data = load(fullfile(REC_DIR, 'rec003.Events.mat'), 'Events');
ev = ev_data.Events;

w_data = load(fullfile(REC_DIR, 'rec003.w_alignment.mat'), 'w_drift_ros');
w_drift = w_data.w_drift_ros;
fprintf('w_drift_ros: offset=%.2f ms, slope=%.8f\n', w_drift(1), w_drift(2));

hnd_fid = fopen(fullfile(REC_DIR, 'rec003.hnd.dat'), 'r');
hnd = fread(hnd_fid, [2, Inf], 'single');   % (2 x N): X, Y; index i = ms i from session_start
fclose(hnd_fid);
n_samples = size(hnd, 2);
fprintf('hnd.dat: %d samples (%.1f s)\n', n_samples, n_samples/1000);

reach_start_ev = double(ev.ReachStart(:));
start_on_ev    = double(ev.StartOn(:));
success_ev     = double(ev.Success(:));
reach_ev       = double(ev.Reach(:));
go_ev          = double(ev.Go(:));
reach_stop_ev  = double(ev.ReachStop(:));
targ_aq_ev     = double(ev.TargAq(:));

n_finite_rs = sum(isfinite(reach_start_ev));
fprintf('ReachStart events: %d finite out of %d\n', n_finite_rs, length(reach_start_ev));

% ── Detect hand onsets from hnd.dat ──────────────────────────────────────────
% Reach onset = hand magnitude goes from 0 to > 0
mag = sqrt(hnd(1,:).^2 + hnd(2,:).^2);
is_touch = mag > 0;
transitions = find(diff(double(is_touch)) == 1) + 1;   % rising edges (1-based)
fprintf('\nDetected %d hand onset transitions in hnd.dat\n', length(transitions));

% ── Match each detected onset to nearest ReachStart event ────────────────────
rs_finite = reach_start_ev(isfinite(reach_start_ev));
offsets = [];
for k = 1:length(transitions)
    t_hnd = transitions(k);
    diffs  = rs_finite - t_hnd;
    [min_diff, nearest_idx] = min(abs(diffs));
    if min_diff < 5000   % only count close matches (within 5s)
        offsets(end+1) = diffs(nearest_idx); %#ok<AGROW>
    end
end
offsets = offsets(:);

fprintf('\nMatched %d onsets to a ReachStart within 5s\n', length(offsets));
if ~isempty(offsets)
    fprintf('Offset (Events.ReachStart - hnd_onset_ms):\n');
    fprintf('  mean   = %.1f ms\n', mean(offsets));
    fprintf('  median = %.1f ms\n', median(offsets));
    fprintf('  std    = %.1f ms\n', std(offsets));
    fprintf('  range  = [%.1f, %.1f] ms\n', min(offsets), max(offsets));
end

% ── Plot 1: Zoomed single trial ───────────────────────────────────────────────
succ_reach_mask = (success_ev == 1) & (reach_ev == 1) & isfinite(reach_start_ev);
succ_idx = find(succ_reach_mask);
trial_i  = succ_idx(ceil(length(succ_idx)/2));   % middle trial

t_start = start_on_ev(trial_i);
t_go    = go_ev(trial_i);
t_rs    = reach_start_ev(trial_i);
t_rsp   = reach_stop_ev(trial_i);
t_taq   = targ_aq_ev(trial_i);

t_zoom_start = t_start - 500;
if isfinite(t_taq)
    t_zoom_end = t_taq + 2000;
else
    t_zoom_end = t_rs + 5000;
end

i0 = max(1,         round(t_zoom_start) + 1);
i1 = min(n_samples, round(t_zoom_end)   + 1);
t_ax_ms = (i0:i1) - 1;
t_ax_s  = (t_ax_ms - t_ax_ms(1)) / 1000;

fig1 = figure('Position', [100 100 1000 450]);
ax1 = subplot(2,1,1); hold on;
plot(ax1, t_ax_s, hnd(1, i0:i1), 'Color', [0.12 0.47 0.71], 'LineWidth', 1);
ylabel(ax1, 'Hand X (raw sensor)');

ax2 = subplot(2,1,2); hold on;
plot(ax2, t_ax_s, hnd(2, i0:i1), 'Color', [1.00 0.50 0.05], 'LineWidth', 1);
ylabel(ax2, 'Hand Y (raw sensor)');
xlabel(ax2, 'Time from zoom start (s)');

event_list = {
    t_start, [0.00 0.00 0.00], '-',  'Start';
    t_go,    [0.00 0.60 0.00], '-',  'Go';
    t_rs,    [1.00 0.55 0.00], '-',  'RchSt';
    t_rsp,   [1.00 0.55 0.00], '--', 'RchSp';
    t_taq,   [0.80 0.00 0.00], '-',  'TrgAq';
};

for ax = [ax1 ax2]
    yl = ylim(ax);
    for e = 1:size(event_list,1)
        t_ev = event_list{e,1};
        if isfinite(t_ev)
            t_s = (t_ev - t_zoom_start) / 1000;
            plot(ax, [t_s t_s], yl, 'Color', [event_list{e,2} 0.8], ...
                'LineStyle', event_list{e,3}, 'LineWidth', 1.5);
            if ax == ax1
                yl2 = ylim(ax1);
                text(ax1, t_s, yl2(1) + 0.95*(yl2(2)-yl2(1)), event_list{e,4}, ...
                    'Color', event_list{e,2}, 'FontSize', 8, ...
                    'HorizontalAlignment', 'center', 'VerticalAlignment', 'top');
            end
        end
    end
end

% Mark detected hand onsets in window
for k = 1:length(transitions)
    t_hnd = transitions(k);
    if t_hnd >= i0 && t_hnd < i1
        t_s = (t_hnd - 1 - t_ax_ms(1)) / 1000;
        for ax = [ax1 ax2]
            yl = ylim(ax);
            plot(ax, [t_s t_s], yl, 'Color', [0.55 0.00 0.83 0.6], ...
                'LineStyle', ':', 'LineWidth', 1.0);
        end
        yl2 = ylim(ax1);
        text(ax1, t_s, yl2(1) + 0.75*(yl2(2)-yl2(1)), 'hnd\uparrow', ...
            'Color', [0.55 0.00 0.83], 'FontSize', 7, ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'top');
    end
end

linkaxes([ax1 ax2], 'x');
med_str = '';
if ~isempty(offsets)
    med_str = sprintf('  Offset median=%.0fms  mean=%.0fms', median(offsets), mean(offsets));
end
sgtitle(sprintf('Zoomed trial %d | StartOn=%.0fms  Go=%.0fms  ReachStart(ev)=%.0fms\n%s', ...
    trial_i, t_start, t_go, t_rs, med_str), 'FontSize', 9);

exportgraphics(fig1, OUT_ZOOM, 'Resolution', 150);
fprintf('\nSaved: %s\n', OUT_ZOOM);

% ── Plot 2: Offset histogram ──────────────────────────────────────────────────
fig2 = figure('Position', [100 100 600 350]);
if ~isempty(offsets)
    histogram(offsets, 50, 'FaceColor', [0.27 0.51 0.71], 'EdgeColor', 'white');
    hold on;
    xline(median(offsets), 'r--', 'LineWidth', 1.5, ...
        'Label', sprintf('median=%.0f ms', median(offsets)), 'LabelHorizontalAlignment', 'left');
    xline(mean(offsets),   '--', 'Color', [1.00 0.65 0.00], 'LineWidth', 1.5, ...
        'Label', sprintf('mean=%.0f ms', mean(offsets)), 'LabelHorizontalAlignment', 'left');
end
xline(0, 'k-', 'LineWidth', 1, 'Label', 'zero');
xlabel('Events.ReachStart − hnd\_onset (ms)');
ylabel('Count');
title(sprintf('Hand onset alignment: Events vs hnd.dat\n260220 rec003'));

exportgraphics(fig2, OUT_HIST, 'Resolution', 150);
fprintf('Saved: %s\n', OUT_HIST);
