% m260303_plot_eye_events.m
% Plot eye H/V for the 3-minute window with the most successful delayed_saccade
% trials in 260220. Task events are annotated with labeled vertical lines.

DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220';
OUT_PATH  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/plot_eye_events_260220_matlab.png';

WINDOW_MS = 3 * 60 * 1000;   % 3 minutes in ms

% Events to annotate: {field, label, color, linestyle}
EVENT_DEFS = {
    'StartOn',    'Start',   [0.00 0.00 0.00], '-';
    'StartAq',    'StAq',    [0.50 0.00 0.50], '--';
    'disTargsOn', 'TargsOn', [0.27 0.51 0.71], '--';
    'Go',         'Go',      [0.00 0.60 0.00], '-';
    'SaccStart',  'SacSt',   [1.00 0.55 0.00], '-';
    'SaccStop',   'SacSp',   [1.00 0.55 0.00], '--';
    'TargAq',     'TrgAq',   [0.80 0.00 0.00], '-';
    'End',        'End',     [0.50 0.50 0.50], ':';
};

% ── 1. Find the best (rec, window) ──────────────────────────────────────────
best_count     = -1;
best_rec       = '';
best_win_start = 0;
best_win_end   = 0;
best_ev        = [];

for rec_idx = [1 2 3]
    rec     = sprintf('%03d', rec_idx);
    ev_path = fullfile(DATA_ROOT, rec, sprintf('rec%s.Events.mat', rec));
    if ~exist(ev_path, 'file'); continue; end
    ev_data = load(ev_path, 'Events');
    ev      = ev_data.Events;

    success = double(ev.Success(:));
    saccade = double(ev.Saccade(:));
    start   = double(ev.StartOn(:));

    is_delayed_sacc = cellfun(@(t) strcmp(t, 'delayed_saccade'), ev.PyTaskType(:));

    is_succ_sacc = (success == 1) & (saccade == 1) & is_delayed_sacc;
    succ_starts  = start(is_succ_sacc);
    succ_starts  = succ_starts(isfinite(succ_starts));
    succ_starts  = sort(succ_starts);

    for i = 1:length(succ_starts)
        t0    = succ_starts(i);
        t1    = t0 + WINDOW_MS;
        count = sum((succ_starts >= t0) & (succ_starts < t1));
        if count > best_count
            best_count     = count;
            best_rec       = rec;
            best_win_start = t0;
            best_win_end   = t1;
            best_ev        = ev;
        end
    end
end

assert(best_count > 0, 'No trials matched the filter (delayed_saccade). Check Events.mat.');

fprintf('Best window: rec%s, %.1fs - %.1fs (%d successful saccade trials)\n', ...
    best_rec, best_win_start/1000, best_win_end/1000, best_count);

% ── 2. Load lp.seye.dat ──────────────────────────────────────────────────────
eye_path = fullfile(DATA_ROOT, best_rec, sprintf('rec%s.lp.seye.dat', best_rec));
raw      = read_dat(eye_path, 2);   % 2 channels: H, V; interleaved float32, 1000 Hz, degrees
eye_h    = raw(1, :);
eye_v    = raw(2, :);
n_samples = length(eye_h);
fprintf('lp.seye.dat: %d samples (%.1f s)\n', n_samples, n_samples/1000);

i0 = max(1,         round(best_win_start) + 1);
i1 = min(n_samples, round(best_win_end)   + 1);

t_ms      = (i0:i1) - 1;
t_s       = (t_ms - t_ms(1)) / 1000;
eye_h_win = eye_h(i0:i1);
eye_v_win = eye_v(i0:i1);

% ── 3. Collect events inside the window ──────────────────────────────────────
n_events      = length(EVENT_DEFS);
event_times_s = cell(n_events, 1);
for e = 1:n_events
    field  = EVENT_DEFS{e, 1};
    vals   = double(best_ev.(field)(:));
    in_win = vals(vals >= best_win_start & vals < best_win_end);
    event_times_s{e} = (in_win - best_win_start) / 1000;
end

n_trials_in_win = sum(double(best_ev.StartOn(:)) >= best_win_start & ...
                      double(best_ev.StartOn(:)) <  best_win_end);
fprintf('Trials in window: %d\n', n_trials_in_win);

all_start_on   = double(best_ev.StartOn(:));
all_task_types = best_ev.PyTaskType(:);
in_win_mask    = all_start_on >= best_win_start & all_start_on < best_win_end;
win_start_ons  = all_start_on(in_win_mask);
win_task_types = all_task_types(in_win_mask);

% ── 4. Plot ───────────────────────────────────────────────────────────────────
fig = figure('Position', [100 100 1400 500]);

label_y_fracs = [0.97, 0.82, 0.67];
ax1 = [];

subplot_data = {
    eye_h_win, 'Eye H (deg)', [0.12 0.47 0.71];
    eye_v_win, 'Eye V (deg)', [1.00 0.50 0.05];
};

for ax_idx = 1:2
    ax = subplot(2, 1, ax_idx);
    if ax_idx == 1; ax1 = ax; end
    hold(ax, 'on');

    plot(ax, t_s, subplot_data{ax_idx,1}, 'Color', subplot_data{ax_idx,3}, 'LineWidth', 0.6);
    ylabel(ax, subplot_data{ax_idx,2}, 'FontSize', 9);
    if ax_idx == 2
        xlabel(ax, 'Time within window (s)', 'FontSize', 9);
    end

    yl = ylim(ax);

    for e = 1:n_events
        color = EVENT_DEFS{e, 3};
        ls    = EVENT_DEFS{e, 4};
        label = EVENT_DEFS{e, 2};
        times = event_times_s{e};

        for ti = 1:length(times)
            t = times(ti);
            plot(ax, [t t], yl, 'Color', [color 0.6], ...
                'LineStyle', ls, 'LineWidth', 0.5);

            if ax_idx == 1
                y_frac = label_y_fracs(mod(e-1, length(label_y_fracs)) + 1);
                if strcmp(EVENT_DEFS{e,1}, 'StartOn')
                    t_ms_val = times(ti) * 1000 + best_win_start;
                    [~, idx] = min(abs(win_start_ons - t_ms_val));
                    tt = win_task_types{idx};
                    lbl_txt = sprintf('Start\n%s', tt);
                else
                    lbl_txt = label;
                end
                text(ax, t, yl(1) + y_frac*(yl(2)-yl(1)), lbl_txt, ...
                    'FontSize', 7, 'Color', color, 'Rotation', 90, ...
                    'VerticalAlignment', 'top', 'HorizontalAlignment', 'right', ...
                    'Clipping', 'on');
            end
        end
    end

    ylim(ax, yl);
    box(ax, 'off');
end

linkaxes(findobj(fig, 'Type', 'Axes'), 'x');

legend_entries = gobjects(n_events, 1);
for e = 1:n_events
    legend_entries(e) = plot(ax1, nan, nan, ...
        'Color', EVENT_DEFS{e,3}, 'LineStyle', EVENT_DEFS{e,4}, 'LineWidth', 1.2, ...
        'DisplayName', sprintf('%s (%s)', EVENT_DEFS{e,2}, EVENT_DEFS{e,1}));
end
legend(ax1, legend_entries, 'Orientation', 'horizontal', 'FontSize', 7, ...
    'Location', 'northoutside', 'Box', 'off');

sgtitle(sprintf('Eye data — 260220 rec%s | %.1fs – %.1fs (%d successful saccade trials)', ...
    best_rec, best_win_start/1000, best_win_end/1000, best_count), 'FontSize', 10);

exportgraphics(fig, OUT_PATH, 'Resolution', 150);
fprintf('Saved: %s\n', OUT_PATH);


% ── Helper ────────────────────────────────────────────────────────────────────
function data = read_dat(filepath, n_channels)
% Read an interleaved float32 .dat file into a (n_channels x N) matrix.
    fid = fopen(filepath, 'rb');
    raw = fread(fid, Inf, 'float32');
    fclose(fid);
    n    = floor(length(raw) / n_channels);
    raw  = raw(1 : n * n_channels);
    data = reshape(raw, n_channels, n);
end
