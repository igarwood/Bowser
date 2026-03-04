%% diagnose_saccade.m
% Plot eye data around TargsOn for all task types with this event.
% Eye data is in rec0xx.lp.seye.dat: 2 interleaved float32 channels (H, V)
% at 1000 Hz, in degrees. Event timestamps are in ms.

%% Configuration
data_root = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260212';
output_dir = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/saccade_diagnosis';
rec_ids = {'001','002','003','004','005','006','007'};
fs = 1000;
pre_ms = 500;
post_ms = 1000;

if ~exist(output_dir, 'dir'), mkdir(output_dir); end

pre_samp = round(pre_ms / 1000 * fs);
post_samp = round(post_ms / 1000 * fs);
time_axis = (-pre_samp:post_samp-1) / fs * 1000;  % ms

for iR = 1:length(rec_ids)
    rec_id = rec_ids{iR};
    rec_dir = fullfile(data_root, rec_id);
    rec_pref = fullfile(rec_dir, sprintf('rec%s', rec_id));

    eye_file = [rec_pref, '.lp.seye.dat'];
    events_file = [rec_pref, '.Events.mat'];

    if ~exist(eye_file, 'file')
        fprintf('rec%s: no lp.seye.dat, skipping\n', rec_id);
        continue;
    end
    if ~exist(events_file, 'file')
        fprintf('rec%s: no Events.mat, skipping\n', rec_id);
        continue;
    end

    % Load eye data: 2 interleaved float32 channels
    fid = fopen(eye_file, 'r');
    raw = fread(fid, Inf, 'single');
    fclose(fid);
    n_samples = length(raw) / 2;
    eye_h = raw(1:2:end);
    eye_v = raw(2:2:end);

    fprintf('\nrec%s: %d samples (%.1fs)\n', rec_id, n_samples, n_samples/fs);
    fprintf('  eye_h: [%.2f, %.2f], mean=%.2f, std=%.2f\n', ...
        min(eye_h), max(eye_h), mean(eye_h), std(eye_h));
    fprintf('  eye_v: [%.2f, %.2f], mean=%.2f, std=%.2f\n', ...
        min(eye_v), max(eye_v), mean(eye_v), std(eye_v));

    % Load Events
    load(events_file, 'Events');
    targs_on = Events.TargsOn(:);
    success = Events.Success(:);
    task_types = Events.PyTaskType(:);

    valid = ~isnan(targs_on);
    fprintf('  Trials: %d, valid TargsOn: %d\n', length(targs_on), sum(valid));

    unique_tasks = unique(task_types(valid));
    fprintf('  Task types with TargsOn:');
    for j = 1:length(unique_tasks)
        fprintf(' %s', unique_tasks{j});
    end
    fprintf('\n');

    % Extract traces grouped by task type
    traces = struct();
    for j = 1:length(unique_tasks)
        task = unique_tasks{j};
        task_key = matlab.lang.makeValidName(task);
        mask = valid & strcmp(task_types, task);
        trial_idx = find(mask);

        h_traces = [];
        v_traces = [];
        succ = [];
        for k = 1:length(trial_idx)
            ti = trial_idx(k);
            center = round(targs_on(ti) / 1000 * fs);
            s = center - pre_samp + 1;
            e = center + post_samp;
            if s < 1 || e > n_samples, continue; end
            h_traces = [h_traces; eye_h(s:e)'];
            v_traces = [v_traces; eye_v(s:e)'];
            succ = [succ; success(ti)];
        end

        if ~isempty(h_traces)
            traces.(task_key).h = h_traces;
            traces.(task_key).v = v_traces;
            traces.(task_key).success = succ;
            traces.(task_key).name = task;
            fprintf('    %s: %d traces\n', task, size(h_traces, 1));
        end
    end

    task_keys = fieldnames(traces);
    n_tasks = length(task_keys);
    if n_tasks == 0
        fprintf('  No traces extracted, skipping plots\n');
        continue;
    end

    % Plot: one row per task type, 3 columns
    f = figure('Visible', 'off', 'Position', [100 100 1800 400*n_tasks]);

    for j = 1:n_tasks
        tk = task_keys{j};
        h = traces.(tk).h;
        v = traces.(tk).v;
        succ = traces.(tk).success;
        task_name = traces.(tk).name;
        n_tr = size(h, 1);

        % Col 1: H traces
        subplot(n_tasks, 3, (j-1)*3 + 1);
        hold on;
        for i = 1:min(n_tr, 80)
            if succ(i)
                plot(time_axis, h(i,:), 'Color', [0.27 0.51 0.71 0.3], 'LineWidth', 0.5);
            else
                plot(time_axis, v(i,:), 'Color', [0.91 0.41 0.41 0.3], 'LineWidth', 0.5);
            end
        end
        xline(0, 'r--', 'LineWidth', 1);
        ylabel(sprintf('%s\n(n=%d)\nEye H (deg)', task_name, n_tr));
        grid on; hold off;
        if j == 1, title('Eye H (blue=success, red=fail)'); end

        % Col 2: V traces
        subplot(n_tasks, 3, (j-1)*3 + 2);
        hold on;
        for i = 1:min(n_tr, 80)
            if succ(i)
                plot(time_axis, v(i,:), 'Color', [0.27 0.51 0.71 0.3], 'LineWidth', 0.5);
            else
                plot(time_axis, v(i,:), 'Color', [0.91 0.41 0.41 0.3], 'LineWidth', 0.5);
            end
        end
        xline(0, 'r--', 'LineWidth', 1);
        ylabel('Eye V (deg)');
        grid on; hold off;
        if j == 1, title('Eye V'); end

        % Col 3: Mean +/- std
        subplot(n_tasks, 3, (j-1)*3 + 3);
        hold on;
        h_mean = mean(h, 1, 'omitnan');
        h_std = std(h, 0, 1, 'omitnan');
        v_mean = mean(v, 1, 'omitnan');
        v_std = std(v, 0, 1, 'omitnan');
        fill([time_axis, fliplr(time_axis)], ...
            [h_mean + h_std, fliplr(h_mean - h_std)], ...
            'b', 'FaceAlpha', 0.2, 'EdgeColor', 'none');
        plot(time_axis, h_mean, 'b-', 'LineWidth', 2);
        fill([time_axis, fliplr(time_axis)], ...
            [v_mean + v_std, fliplr(v_mean - v_std)], ...
            'r', 'FaceAlpha', 0.2, 'EdgeColor', 'none');
        plot(time_axis, v_mean, 'r-', 'LineWidth', 2);
        xline(0, 'k--', 'LineWidth', 1);
        legend('', 'H mean', '', 'V mean', 'Location', 'best');
        ylabel('deg');
        grid on; hold off;
        if j == 1, title('Mean +/- std'); end
    end

    % Add x labels to bottom row
    for col = 1:3
        subplot(n_tasks, 3, (n_tasks-1)*3 + col);
        xlabel('Time from TargsOn (ms)');
    end

    sgtitle(sprintf('rec%s - Eye data around TargsOn', rec_id), ...
        'FontSize', 14, 'FontWeight', 'bold');

    out_path = fullfile(output_dir, sprintf('rec%s_eye_around_targson.png', rec_id));
    saveas(f, out_path);
    close(f);
    fprintf('  Saved: %s\n', out_path);
end

fprintf('\nDone.\n');
