function plot_performance_over_days()
% PLOT_PERFORMANCE_OVER_DAYS
% One-figure summary: number of successful trials per day.
% Panels: All trials | Reach trials | one panel per task type.
%
% Reads AllTrials.mat for each day (includes successful and failed trials).

DATA_ROOT  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig';
FIGURE_DIR = fullfile(DATA_ROOT, 'figures', 'indie');

% Tableau 10 palette — muted, harmonious, distinguishable
TASK_COLORS = containers.Map({ ...
    'simple_touch_task',          ...
    'simple_saccade_touch_task',  ...
    'simple_touch_and_look_task', ...
    'delayed_saccade',            ...
    'delayed_saccade_touch',      ...
    'delayed_reach_and_saccade',  ...
    'luminance_reward_selection'}, ...
    {[78 121 167]/255, [242 142  43]/255, [ 89 161  79]/255, ...
     [225  87  89]/255, [176 122 161]/255, [156 117  95]/255, ...
     [237 201  72]/255});

TASK_LABELS = containers.Map({ ...
    'simple_touch_task',          ...
    'simple_saccade_touch_task',  ...
    'simple_touch_and_look_task', ...
    'delayed_saccade',            ...
    'delayed_saccade_touch',      ...
    'delayed_reach_and_saccade',  ...
    'luminance_reward_selection'}, ...
    {'Simple Touch', 'Simple Sacc+Touch', 'Simple Touch+Look', ...
     'Delayed Saccade', 'Delayed Sacc+Touch', 'Delayed Reach+Sacc', ...
     'Luminance Reward'});

% ── Find days with AllTrials.mat ──────────────────────────────────────────
d = dir(DATA_ROOT);
days = {};
for i = 1:numel(d)
    if d(i).isdir && ~startsWith(d(i).name, '.')
        at_path = fullfile(DATA_ROOT, d(i).name, 'mat', 'AllTrials.mat');
        if isfile(at_path)
            days{end+1} = d(i).name; %#ok<AGROW>
        end
    end
end
days   = sort(days);
n_days = numel(days);
fprintf('Days with AllTrials.mat: %s\n', strjoin(days, ', '));

% ── First pass: discover all task types ──────────────────────────────────
all_tasks = {};
for di = 1:n_days
    S      = load(fullfile(DATA_ROOT, days{di}, 'mat', 'AllTrials.mat'), 'AllTrials');
    trials = num2cell(S.AllTrials);
    for ti = 1:numel(trials)
        tt = trials{ti}.PyTaskType;
        if ~any(strcmp(all_tasks, tt))
            all_tasks{end+1} = tt; %#ok<AGROW>
        end
    end
end
all_tasks = sort(all_tasks);
n_tasks   = numel(all_tasks);
fprintf('Task types: %s\n', strjoin(all_tasks, ', '));

% ── Second pass: count successes per day ─────────────────────────────────
all_success   = zeros(1, n_days);
reach_success = zeros(1, n_days);
task_success  = zeros(n_tasks, n_days);

for di = 1:n_days
    S      = load(fullfile(DATA_ROOT, days{di}, 'mat', 'AllTrials.mat'), 'AllTrials');
    trials = num2cell(S.AllTrials);
    fprintf('  %s: %d trials\n', days{di}, numel(trials));

    for ti = 1:numel(trials)
        t   = trials{ti};
        suc = double(t.Success == 1);

        all_success(di) = all_success(di) + suc;

        if isfield(t, 'Reach') && ~isempty(t.Reach) && ...
                isnumeric(t.Reach) && ~isnan(t.Reach) && t.Reach == 1
            reach_success(di) = reach_success(di) + suc;
        end

        tk_idx = find(strcmp(all_tasks, t.PyTaskType), 1);
        task_success(tk_idx, di) = task_success(tk_idx, di) + suc;
    end
end

% ── Layout ───────────────────────────────────────────────────────────────
n_panels = 2 + n_tasks;
n_cols   = min(n_panels, 4);
n_rows   = ceil(n_panels / n_cols);

x      = 1:n_days;
x_lbls = cellfun(@(d) d(3:end), days, 'UniformOutput', false);  % strip '26'

fig = figure('Position', [100 100 340*n_cols 260*n_rows]);

% Panel 1 — All trials
ax = subplot(n_rows, n_cols, 1);
draw_panel(ax, x, x_lbls, all_success, [186 176 172]/255, 'All Trials', ...
           max(all_success) * 1.1 + 1);

% Panel 2 — Reach trials
ax = subplot(n_rows, n_cols, 2);
draw_panel(ax, x, x_lbls, reach_success, [118 183 178]/255, 'Reach Trials', ...
           max(reach_success) * 1.1 + 1);

% Per-task panels
for tk = 1:n_tasks
    task = all_tasks{tk};
    c    = [0.5 0.5 0.5];
    lbl  = strrep(task, '_', ' ');
    if isKey(TASK_COLORS, task), c   = TASK_COLORS(task); end
    if isKey(TASK_LABELS, task), lbl = TASK_LABELS(task); end

    ax = subplot(n_rows, n_cols, 2 + tk);
    draw_panel(ax, x, x_lbls, task_success(tk, :), c, lbl, ...
               max(task_success(tk, :)) * 1.1 + 1);
end

sgtitle('Bowser — Successes Per Day', 'FontSize', 14, 'FontWeight', 'bold');

out_path = fullfile(FIGURE_DIR, 'performance_over_days.png');
saveas(fig, out_path);
fprintf('Saved: %s\n', out_path);
end


function draw_panel(ax, x, x_lbls, counts, color, title_str, y_max)
bar(ax, x, counts, 'FaceColor', color, 'EdgeColor', 'none');
set(ax, 'XTick', x, 'XTickLabel', x_lbls, 'XTickLabelRotation', 45, 'FontSize', 9);
xlabel(ax, 'Day',       'FontSize', 9);
ylabel(ax, 'Successes', 'FontSize', 9);
title(ax,  title_str,   'FontSize', 10, 'FontWeight', 'bold');
ylim(ax, [0, y_max]);
grid(ax, 'on');
end
