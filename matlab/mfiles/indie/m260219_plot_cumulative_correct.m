function plot_cumulative_correct()
% PLOT_CUMULATIVE_CORRECT
% For each day with a Trials.mat file, plot the cumulative number of
% correct trials per task type in 10-minute time bins.
%
% Assumes 0 minutes between recordings.

DATA_ROOT  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig';
FIGURE_DIR = fullfile(DATA_ROOT, 'figures', 'indie');
BIN_MIN    = 10;  % minutes per bin

task_colors = containers.Map({ ...
    'simple_touch_task',          ...
    'simple_saccade_touch_task',  ...
    'simple_touch_and_look_task', ...
    'delayed_saccade',            ...
    'delayed_saccade_touch',      ...
    'delayed_reach_and_saccade'}, ...
    {[31 119 180]/255, [255 127  14]/255, [ 44 160  44]/255, ...
     [214  39  40]/255, [148 103 189]/255, [140  86  75]/255});

task_labels = containers.Map({ ...
    'simple_touch_task',          ...
    'simple_saccade_touch_task',  ...
    'simple_touch_and_look_task', ...
    'delayed_saccade',            ...
    'delayed_saccade_touch',      ...
    'delayed_reach_and_saccade'}, ...
    {'Simple Touch', 'Simple Sacc+Touch', 'Simple Touch+Look', ...
     'Delayed Saccade', 'Delayed Sacc+Touch', 'Delayed Reach+Sacc'});

% Find days with Trials.mat
d = dir(DATA_ROOT);
days = {};
for i = 1:numel(d)
    if d(i).isdir && ~startsWith(d(i).name, '.')
        trial_path = fullfile(DATA_ROOT, d(i).name, 'mat', 'Trials.mat');
        if isfile(trial_path)
            days{end+1} = d(i).name; %#ok<AGROW>
        end
    end
end
days = sort(days);
fprintf('Days with Trials.mat: %s\n', strjoin(days, ', '));

% Compute global y-axis max across all days
global_max = 0;
for di = 1:numel(days)
    S = load(fullfile(DATA_ROOT, days{di}, 'mat', 'Trials.mat'), 'Trials');
    global_max = global_max + numel(S.Trials);  % upper bound; refined below
end
% More accurate: count trials with valid StartOn
global_max = 0;
for di = 1:numel(days)
    S = load(fullfile(DATA_ROOT, days{di}, 'mat', 'Trials.mat'), 'Trials');
    t_arr = S.Trials;
    if isstruct(t_arr), t_arr = num2cell(t_arr); end
    n = sum(cellfun(@(t) ~isnan(t.StartOn), t_arr));
    global_max = max(global_max, n);
end
ylim_val = global_max * 1.05;

for di = 1:numel(days)
    day = days{di};
    fprintf('Processing %s...\n', day);
    plot_day(day, DATA_ROOT, FIGURE_DIR, BIN_MIN, task_colors, task_labels, ylim_val);
end

fprintf('Done.\n');
end


function plot_day(day, DATA_ROOT, FIGURE_DIR, BIN_MIN, task_colors, task_labels, ylim_val)

trial_path = fullfile(DATA_ROOT, day, 'mat', 'Trials.mat');
S = load(trial_path, 'Trials');
trials = S.Trials;  % struct array or cell array

% Normalize to cell array of structs
if isstruct(trials)
    trials = num2cell(trials);
end

% Build absolute timestamps (ms), assuming 0 gap between recs
recs = unique(cellfun(@(t) t.Rec, trials, 'UniformOutput', false));
recs = sort(recs);

abs_times  = [];
task_types = {};
successes  = [];

offset_ms = 0;

for ri = 1:numel(recs)
    rec = recs{ri};
    mask = cellfun(@(t) strcmp(t.Rec, rec), trials);
    rec_trials = trials(mask);

    % Only trials with valid StartOn
    valid_mask = cellfun(@(t) ~isnan(t.StartOn), rec_trials);
    valid_trials = rec_trials(valid_mask);

    if isempty(valid_trials)
        continue
    end

    for ti = 1:numel(valid_trials)
        t = valid_trials{ti};
        abs_times(end+1)  = offset_ms + t.StartOn; %#ok<AGROW>
        task_types{end+1} = t.PyTaskType;           %#ok<AGROW>
        successes(end+1)  = double(t.Success);      %#ok<AGROW>
    end

    rec_max = max(cellfun(@(t) t.StartOn, valid_trials));
    offset_ms = offset_ms + rec_max;
end

if isempty(abs_times)
    fprintf('  %s: no valid timestamps, skipping\n', day);
    return
end

total_min  = max(abs_times) / 60000;
bin_edges  = 0 : BIN_MIN : (total_min + BIN_MIN);  % minutes
abs_min    = abs_times / 60000;

unique_tasks = unique(task_types);

fig = figure();
hold on;

legend_handles = gobjects(0);
legend_labels  = {};

for ti = 1:numel(unique_tasks)
    task = unique_tasks{ti};
    task_mask = strcmp(task_types, task);

    t_min = abs_min(task_mask);
    s     = successes(task_mask);

    [t_min_sorted, order] = sort(t_min);
    s_sorted = s(order);

    cum_at_edges = zeros(1, numel(bin_edges));
    for bi = 1:numel(bin_edges)
        cum_at_edges(bi) = sum(s_sorted(t_min_sorted <= bin_edges(bi)));
    end

    if isKey(task_colors, task)
        c = task_colors(task);
    else
        c = rand(1,3);
    end
    if isKey(task_labels, task)
        lbl = task_labels(task);
    else
        lbl = task;
    end

    h = stairs(bin_edges, cum_at_edges, 'Color', c, 'LineWidth', 2);
    legend_handles(end+1) = h; %#ok<AGROW>
    legend_labels{end+1}  = lbl; %#ok<AGROW>
end

% Touch/Reach line: all tasks except delayed_saccade
tr_mask = ~strcmp(task_types, 'delayed_saccade');
if any(tr_mask)
    [t_sorted, ord] = sort(abs_min(tr_mask));
    s_sorted = successes(tr_mask);
    s_sorted = s_sorted(ord);
    cum_tr = arrayfun(@(e) sum(s_sorted(t_sorted <= e)), bin_edges);
    h = stairs(bin_edges, cum_tr, 'Color', 'k', 'LineStyle', '--', 'LineWidth', 2);
    legend_handles(end+1) = h; %#ok<AGROW>
    legend_labels{end+1}  = 'Touch/Reach'; %#ok<AGROW>
end

% All trials line
[t_sorted, ord] = sort(abs_min);
s_sorted = successes(ord);
cum_all = arrayfun(@(e) sum(s_sorted(t_sorted <= e)), bin_edges);
h = stairs(bin_edges, cum_all, 'Color', 'k', 'LineStyle', '-', 'LineWidth', 2);
legend_handles(end+1) = h; %#ok<AGROW>
legend_labels{end+1}  = 'All'; %#ok<AGROW>

xlabel('Time (minutes)', 'FontSize', 12);
ylabel('Cumulative correct trials', 'FontSize', 12);
title(sprintf('Cumulative correct trials — Day %s', day), 'FontSize', 13);
legend(legend_handles, legend_labels, 'Location', 'northwest', 'FontSize', 9);
xlim([0, bin_edges(end)]);
ylim([0, ylim_val]);
grid on;

out_path = fullfile(FIGURE_DIR, sprintf('%s_cumulative_correct.png', day));
saveas(fig, out_path);
fprintf('  Saved: %s\n', out_path);
close(fig);
end
