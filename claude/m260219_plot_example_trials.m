% plot_example_trials_260219.m
% One example trial per task type for day 260219.
%
% Left panel per task:  spatial view — targets, eye trace, hand trace (degrees).
% Right panel per task: time series of eye H/V and hand X/Y with event markers.
% Output: plot_example_trials_260219.png

DAY       = '260220';
DATA_ROOT = ['/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/', DAY];
OUT_PATH  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/plot_example_trials_260219.png';
OFFSCREEN = -100.0;

% ── Load Trials.mat ───────────────────────────────────────────────────────────
S = load(fullfile(DATA_ROOT, 'mat', 'Trials.mat'));
T = S.Trials;

% ── Task types and example trial selection ────────────────────────────────────
task_types = unique({T.PyTaskType});
N          = numel(task_types);
success    = [T.Success];

examples = zeros(1, N);  % index into T (0 = no successful trial found)
for k = 1:N
    idxs = find(strcmp({T.PyTaskType}, task_types{k}) & success == 1, 1);
    if ~isempty(idxs)
        examples(k) = idxs;
    end
end

CHUNK = 4;
n_pages = ceil(N / CHUNK);

% ── Cached rec data ───────────────────────────────────────────────────────────
eye_cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
hnd_cache = containers.Map('KeyType', 'char', 'ValueType', 'any');

theta = linspace(0, 2*pi, 100);  % for drawing acceptance-window circles

event_defs = {
    'TargsOn',    'TargsOn',  [0.53 0.53 0.53];
    'Go',         'Go',       [0.91 0.30 0.24];
    'StartAq',    'Acq',      [0.15 0.68 0.38];
    'TargAq',     'TargAq',   [0.16 0.50 0.73];
    'ReachStart', 'Reach',    [0.90 0.49 0.13];
    'SaccStart',  'Sacc',     [0.61 0.35 0.71];
};

% ── Main loop: one figure per page of CHUNK task types ───────────────────────
for page = 1:n_pages
    row_start = (page-1)*CHUNK + 1;
    row_end   = min(page*CHUNK, N);
    n_rows    = row_end - row_start + 1;

    fig = figure('Position', [100 100 1400 450*n_rows]);
    tl  = tiledlayout(fig, n_rows, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    title(tl, sprintf('Example Trials — Bowser %s  (%d/%d)', DAY, page, n_pages), ...
        'FontSize', 14, 'FontWeight', 'bold');
    out_path = strrep(OUT_PATH, '.png', sprintf('_%d.png', page));

    
for row = 1:n_rows
    k    = row_start + row - 1;
    tt   = task_types{k};
    tidx = examples(k);

    ax_sp   = nexttile(tl, (row-1)*2 + 1);
    ax_time = nexttile(tl, (row-1)*2 + 2);

    if tidx == 0
        set(ax_sp,   'Visible', 'off');
        set(ax_time, 'Visible', 'off');
        continue
    end

    trial    = T(tidx);
    start_on = double(trial.StartOn);
    duration = double(trial.End);  % ms, already relative to StartOn

    % Rec string for file paths
    if isnumeric(trial.Rec)
        rec_str = sprintf('%03d', trial.Rec);
    else
        rec_str = char(trial.Rec);
    end

    % ── Load binary rec data (lazy cache) ────────────────────────────────
    if ~isKey(eye_cache, rec_str)
        fpath = fullfile(DATA_ROOT, rec_str, sprintf('rec%s.lp.seye.dat', rec_str));
        fid   = fopen(fpath, 'r');
        raw   = fread(fid, Inf, 'float32=>double');
        fclose(fid);
        eye_cache(rec_str) = reshape(raw, 2, [])';  % Nx2, degrees
    end
    if ~isKey(hnd_cache, rec_str)
        fpath = fullfile(DATA_ROOT, rec_str, sprintf('rec%s.scaledhnd.dat', rec_str));
        fid   = fopen(fpath, 'r');
        raw   = fread(fid, Inf, 'float32=>double');
        fclose(fid);
        hnd_cache(rec_str) = reshape(raw, 2, [])';  % Nx2, visual degrees (-100 = off-screen)
    end

    eye_all = eye_cache(rec_str);
    hnd_all = hnd_cache(rec_str);

    % Slice trial epoch (start_on is 0-indexed ms sample within rec)
    i0 = max(1, round(start_on) + 1);
    i1 = min([round(start_on + duration), size(eye_all,1), size(hnd_all,1)]);

    eye_seg = eye_all(i0:i1, :);  % Mx2, degrees
    hnd_seg = hnd_all(i0:i1, :);  % Mx2, visual degrees
    t_ms    = (0 : size(eye_seg,1)-1)';

    % Mask off-screen sentinel (-100)
    on_screen = hnd_seg(:,1) > OFFSCREEN + 1;
    hnd_deg   = hnd_seg;
    hnd_deg(~on_screen, :) = NaN;

    % ── Target geometry ───────────────────────────────────────────────────
    tv = trial.TargetValues;
    tc = trial.TargetConfigs;
    % Unwrap cell arrays (can occur when struct fields have mixed types)
    if iscell(tv) && ~isempty(tv), tv = tv{1}; end
    if iscell(tc) && ~isempty(tc), tc = tc{1}; end
    if ~isstruct(tv) || isempty(tv), tv = struct([]); end
    if ~isstruct(tc) || isempty(tc), tc = struct([]); end
    n_targs = numel(tv);
    fprintf('  row %d (%s): n_targs=%d, n_configs=%d\n', row, tt, n_targs, numel(tc));

    % Selected target index (1-based, matching tv indexing)
    if isfield(trial, 'ChosenTarget') && ~isnan(double(trial.ChosenTarget))
        selected_ti = double(trial.ChosenTarget);
    else
        selected_ti = -1;  % unknown — all targets drawn at full prominence
    end

    % ── LEFT: spatial panel ───────────────────────────────────────────────
    hold(ax_sp, 'on');

    all_x = zeros(1, n_targs);
    all_y = zeros(1, n_targs);
    all_w = ones(1, n_targs);

    for ti = 1:n_targs
        x   = double(tv(ti).radius) * cosd(double(tv(ti).angle));
        y   = double(tv(ti).radius) * sind(double(tv(ti).angle));
        col = double(tv(ti).color) / 255;
        if numel(tc) >= ti
            cfg = tc(ti);
        elseif numel(tc) >= 1
            cfg = tc(1);
        else
            cfg = [];
        end
        if ~isempty(cfg)
            win = double(cfg.window_size);
        else
            win = 3;  % default fallback
        end
        tw  = double(tv(ti).width);
        th  = double(tv(ti).height);

        is_selected = (ti == selected_ti);
        if is_selected || selected_ti < 0
            face_alpha = 1.0;
            edge_col   = 'k';
            win_col    = col;
            win_lw     = 1.2;
        else
            % Blend color 75% toward white to de-emphasise non-selected targets
            faded      = col + (1 - col) * 0.75;
            face_alpha = 0.35;
            edge_col   = faded;
            win_col    = faded;
            win_lw     = 0.7;
        end

        % Filled target rectangle
        rectangle('Parent', ax_sp, 'Position', [x - tw/2, y - th/2, tw, th], ...
            'FaceColor', col, 'FaceAlpha', face_alpha, 'EdgeColor', edge_col, 'LineWidth', 0.8);
        % Dashed acceptance-window circle
        plot(ax_sp, x + win*cos(theta), y + win*sin(theta), '--', ...
            'Color', win_col, 'LineWidth', win_lw, 'HandleVisibility', 'off');
        % Target label
        text(ax_sp, x, y + win + 0.3, char(tv(ti).name), ...
            'FontSize', 6, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', ...
            'Color', win_col);

        all_x(ti) = x;
        all_y(ti) = y;
        all_w(ti) = win;
    end

    % Eye trace
    h_eye = plot(ax_sp, eye_seg(:,1), eye_seg(:,2), ...
        'Color', [0.27 0.51 0.71], 'LineWidth', 1.0, 'DisplayName', 'Eye');
    plot(ax_sp, eye_seg(1,1), eye_seg(1,2), 'o', ...
        'Color', [0.27 0.51 0.71], 'MarkerSize', 4, 'HandleVisibility', 'off');

    % Hand trace
    h_hnd = plot(ax_sp, hnd_deg(:,1), hnd_deg(:,2), ...
        'Color', [0.85 0.45 0.0], 'LineWidth', 1.0, 'DisplayName', 'Hand');
    first_on = find(on_screen, 1);
    if ~isempty(first_on)
        plot(ax_sp, hnd_deg(first_on,1), hnd_deg(first_on,2), 'o', ...
            'Color', [0.85 0.45 0.0], 'MarkerSize', 4, 'HandleVisibility', 'off');
    end

    % Square axis limits centred on targets
    if n_targs > 0
        margin = 3;
        xlo  = min(all_x - all_w) - margin;
        xhi  = max(all_x + all_w) + margin;
        ylo  = min(all_y - all_w) - margin;
        yhi  = max(all_y + all_w) + margin;
        cx   = (xlo + xhi) / 2;
        cy   = (ylo + yhi) / 2;
        half = max((xhi - xlo)/2, (yhi - ylo)/2);
        xlim(ax_sp, [cx - half, cx + half]);
        ylim(ax_sp, [cy - half, cy + half]);
    end
    xline(ax_sp, 0, 'Color', 'k', 'LineWidth', 0.3, 'Alpha', 0.3, 'HandleVisibility', 'off');
    yline(ax_sp, 0, 'Color', 'k', 'LineWidth', 0.3, 'Alpha', 0.3, 'HandleVisibility', 'off');
    xlabel(ax_sp, 'H (deg)', 'FontSize', 8);
    ylabel(ax_sp, 'V (deg)', 'FontSize', 8);
    legend(ax_sp, [h_eye, h_hnd], {'Eye', 'Hand'}, 'FontSize', 7, 'Location', 'northeast');
    title(ax_sp, sprintf('%s\nrec%s, trial %d, %.0f ms', tt, rec_str, trial.Trial, duration), ...
        'FontSize', 8, 'FontWeight', 'bold');
    ax_sp.FontSize = 7;

    % ── RIGHT: time series ────────────────────────────────────────────────
    hold(ax_time, 'on');

    yyaxis(ax_time, 'left');
    h1 = plot(ax_time, t_ms, eye_seg(:,1), 'Color', [0.27 0.51 0.71], 'LineWidth', 0.8);
    h2 = plot(ax_time, t_ms, eye_seg(:,2), '--', 'Color', [0.40 0.70 0.90], 'LineWidth', 0.8);
    ax_time.YColor = [0.27 0.51 0.71];
    ylabel(ax_time, 'Eye (deg)', 'FontSize', 8);

    yyaxis(ax_time, 'right');
    h3 = plot(ax_time, t_ms, hnd_deg(:,1), 'Color', [0.85 0.45 0.0], 'LineWidth', 0.8);
    h4 = plot(ax_time, t_ms, hnd_deg(:,2), '--', 'Color', [1.0 0.75 0.0], 'LineWidth', 0.8);
    ax_time.YColor = [0.85 0.45 0.0];
    ylabel(ax_time, 'Hand (deg)', 'FontSize', 8);

    % Event markers on left axis
    yyaxis(ax_time, 'left');
    yls = ylim(ax_time);
    for ei = 1:size(event_defs, 1)
        fld   = event_defs{ei, 1};
        label = event_defs{ei, 2};
        col   = event_defs{ei, 3};
        if isfield(trial, fld)
            val = double(trial.(fld));
            if ~isnan(val) && val > 0 && val <= duration
                xline(ax_time, val, '--', 'Color', col, 'LineWidth', 1.0, ...
                    'Alpha', 0.8, 'HandleVisibility', 'off');
                text(ax_time, val + 2, yls(2) * 0.95, label, ...
                    'Rotation', 90, 'FontSize', 6, 'VerticalAlignment', 'top', ...
                    'Color', col, 'HorizontalAlignment', 'left', 'Clipping', 'on');
            end
        end
    end

    xlabel(ax_time, 'Time from trial start (ms)', 'FontSize', 8);
    title(ax_time, sprintf('Time series — %s', strrep(tt, '_', ' ')), 'FontSize', 8);
    legend(ax_time, [h1, h2, h3, h4], {'Eye H', 'Eye V', 'Hnd X', 'Hnd Y'}, ...
        'FontSize', 6, 'Location', 'northwest', 'NumColumns', 2);
    ax_time.FontSize = 7;
end  % row loop

    exportgraphics(fig, out_path, 'Resolution', 120);
    fprintf('Saved: %s\n', out_path);
end  % page loop
