% plot_hand_events_260220.m
% Plot hand X/Y for the 3-minute window with the most successful reach
% trials in 260220. Task events are annotated with labeled vertical lines.

DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220';
OUT_PATH  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/plot_hand_events_260220_matlab.png';

WINDOW_MS = 3 * 60 * 1000;   % 3 minutes in ms

% Events to annotate: {field, label, color, linestyle}
EVENT_DEFS = {
    'StartOn',    'Start',  [0.00 0.00 0.00], '-';
    'disTargsOn', 'TargsOn',[0.27 0.51 0.71], '--';
    'Go',         'Go',     [0.00 0.60 0.00], '-';
    'ReachStart', 'RchSt',  [1.00 0.55 0.00], '-';
    'ReachStop',  'RchSp',  [1.00 0.55 0.00], '--';
    'TargAq',     'TrgAq',  [0.80 0.00 0.00], '-';
    'End',        'End',    [0.50 0.50 0.50], ':';
};

% ── 1. Find the best (rec, window) ──────────────────────────────────────────
best_count = -1;
best_rec   = '';
best_win_start = 0;
best_win_end   = 0;
best_ev = [];

for rec_idx = [1 2 3]
    rec = sprintf('%03d', rec_idx);
    ev_path = fullfile(DATA_ROOT, rec, sprintf('rec%s.Events.mat', rec));
    ev_data = load(ev_path, 'Events');
    ev = ev_data.Events;

    success = double(ev.Success(:));
    reach   = double(ev.Reach(:));
    start   = double(ev.StartOn(:));

    is_delayed    = cellfun(@(t) strcmp(t, 'delayed_reach'), ev.PyTaskType(:));

    % Min peripheral (radius>0) window_size per trial
    % UsedValues is a cell array of structs in MATLAB
    n_trials = length(success);
    periph_win = inf(n_trials, 1);
    for ti = 1:n_trials
        uv_i = ev.UsedValues{ti};
        ws = inf;
        for j = 0:5
            r_field  = sprintf('targ%d_radius', j);
            ws_field = sprintf('targ%d_window_size', j);
            if isfield(uv_i, r_field) && isfield(uv_i, ws_field)
                if double(uv_i.(r_field)) > 0
                    ws = min(ws, double(uv_i.(ws_field)));
                end
            end
        end
        periph_win(ti) = ws;
    end

    is_succ_reach = (success == 1) & (reach == 1) & is_delayed & (periph_win < 10);
    succ_starts   = start(is_succ_reach);
    succ_starts   = succ_starts(isfinite(succ_starts));
    succ_starts   = sort(succ_starts);

    for i = 1:length(succ_starts)
        t0 = succ_starts(i);
        t1 = t0 + WINDOW_MS;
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

assert(best_count > 0, 'No trials matched the filter (delayed_reach + periph_win < 10). Check Events.mat.');

fprintf('Best window: rec%s, %.1fs – %.1fs (%d successful reach trials)\n', ...
    best_rec, best_win_start/1000, best_win_end/1000, best_count);

% ── 2. Load hnd.dat ──────────────────────────────────────────────────────────
hnd_path = fullfile(DATA_ROOT, best_rec, sprintf('rec%s.hnd.dat', best_rec));
raw = read_dat(hnd_path, 2);   % 2 channels, interleaved float32
hnd_x = raw(1, :);
hnd_y = raw(2, :);
n_samples = length(hnd_x);
fprintf('hnd.dat: %d samples (%.1f s)\n', n_samples, n_samples/1000);

i0 = max(1,         round(best_win_start) + 1);   % 1-based index
i1 = min(n_samples, round(best_win_end)   + 1);

t_ms  = (i0:i1) - 1;                              % ms from session start
t_s   = (t_ms - t_ms(1)) / 1000;                  % seconds within window
hnd_x_win = hnd_x(i0:i1);
hnd_y_win = hnd_y(i0:i1);

% ── 3. Collect events inside the window ──────────────────────────────────────
n_events = length(EVENT_DEFS);
event_times_s = cell(n_events, 1);
for e = 1:n_events
    field = EVENT_DEFS{e, 1};
    vals  = double(best_ev.(field)(:));
    in_win = vals(vals >= best_win_start & vals < best_win_end);
    event_times_s{e} = (in_win - best_win_start) / 1000;   % s within window
end

n_trials_in_win = sum(double(best_ev.StartOn(:)) >= best_win_start & ...
                      double(best_ev.StartOn(:)) <  best_win_end);
fprintf('Trials in window: %d\n', n_trials_in_win);

% Build StartOn -> task type lookup for trials in window
all_start_on  = double(best_ev.StartOn(:));
all_task_types = best_ev.PyTaskType(:);   % cell array of strings
in_win_mask   = all_start_on >= best_win_start & all_start_on < best_win_end;
win_start_ons = all_start_on(in_win_mask);
win_task_types = all_task_types(in_win_mask);

% ── 2b. Load scaledhnd.dat ───────────────────────────────────────────────────
scaledhnd_path = fullfile(DATA_ROOT, best_rec, sprintf('rec%s.scaledhnd.dat', best_rec));
shnd = read_dat(scaledhnd_path, 2);
shnd_x_win = shnd(1, i0:i1);
shnd_y_win = shnd(2, i0:i1);
% no-touch coded as -100; mask for plotting
shnd_x_win(shnd_x_win <= -99) = nan;
shnd_y_win(shnd_y_win <= -99) = nan;
fprintf('scaledhnd.dat: %d samples\n', size(shnd, 2));

% ── 4. Plot ───────────────────────────────────────────────────────────────────
fig = figure('Position', [100 100 1400 800]);

label_y_fracs = [0.97, 0.82, 0.67];
ax1 = [];   % top axes handle, captured on first iteration for legend

subplot_data = {
    hnd_x_win,   'Hand X (raw sensor)', [0.12 0.47 0.71];
    hnd_y_win,   'Hand Y (raw sensor)', [1.00 0.50 0.05];
    shnd_x_win,  'Hand X (deg)',        [0.12 0.47 0.71];
    shnd_y_win,  'Hand Y (deg)',        [1.00 0.50 0.05];
};

for ax_idx = 1:4
    ax = subplot(4, 1, ax_idx);
    if ax_idx == 1; ax1 = ax; end
    hold(ax, 'on');

    plot(ax, t_s, subplot_data{ax_idx,1}, 'Color', subplot_data{ax_idx,3}, 'LineWidth', 0.6);
    ylabel(ax, subplot_data{ax_idx,2}, 'FontSize', 9);
    if ax_idx == 4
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

            % Label only on top subplot
            if ax_idx == 1
                y_frac = label_y_fracs(mod(e-1, length(label_y_fracs)) + 1);
                if strcmp(EVENT_DEFS{e,1}, 'StartOn')
                    % Find matching task type by StartOn time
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

% Link x-axes
linkaxes(findobj(fig, 'Type', 'Axes'), 'x');

% Legend
legend_entries = gobjects(n_events, 1);
for e = 1:n_events
    legend_entries(e) = plot(ax1, nan, nan, ...
        'Color', EVENT_DEFS{e,3}, 'LineStyle', EVENT_DEFS{e,4}, 'LineWidth', 1.2, ...
        'DisplayName', sprintf('%s (%s)', EVENT_DEFS{e,2}, EVENT_DEFS{e,1}));
end
legend(ax1, legend_entries, 'Orientation', 'horizontal', 'FontSize', 7, ...
    'Location', 'northoutside', 'Box', 'off');

sgtitle(sprintf('Hand data — 260220 rec%s | %.1fs – %.1fs (%d successful reach trials)', ...
    best_rec, best_win_start/1000, best_win_end/1000, best_count), 'FontSize', 10);

exportgraphics(fig, OUT_PATH, 'Resolution', 150);
fprintf('Saved: %s\n', OUT_PATH);


% ── Helper ───────────────────────────────────────────────────────────────────
function data = read_dat(filepath, n_channels)
% Read an interleaved float32 .dat file into a (n_channels x N) matrix.
    fid = fopen(filepath, 'rb');
    raw = fread(fid, Inf, 'float32');
    fclose(fid);
    n = floor(length(raw) / n_channels);
    raw = raw(1 : n * n_channels);
    data = reshape(raw, n_channels, n);
end
