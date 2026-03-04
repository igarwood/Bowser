% m260303_plot_example_trials_gui.m
% Interactive GUI for browsing example trials — Bowser 260220.
% Dropdown to select PyTaskType; ◀/▶ buttons to step through trials.

function m260303_plot_example_trials_gui()

DAY       = '260220';
DATA_ROOT = ['/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/', DAY];
OFFSCREEN = -100.0;

theta      = linspace(0, 2*pi, 100);
event_defs = {
    'TargsOn',    'TargsOn',  [0.53 0.53 0.53];
    'Go',         'Go',       [0.91 0.30 0.24];
    'StartAq',    'StartAcq',      [0.15 0.68 0.38];
    'TargAq',     'TargAq',   [0.16 0.50 0.73];
    'ReachStart', 'Reach',    [0.90 0.49 0.13];
    'SaccStart',  'Sacc',     [0.61 0.35 0.71];
};

% ── Load Trials ───────────────────────────────────────────────────────────────
S = load(fullfile(DATA_ROOT, 'mat', 'Trials.mat'));
T = S.Trials;

task_types    = unique({T.PyTaskType});
trial_indices = cell(1, numel(task_types));
for k = 1:numel(task_types)
    trial_indices{k} = find(strcmp({T.PyTaskType}, task_types{k}));
end

% ── Caches ────────────────────────────────────────────────────────────────────
eye_cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
hnd_cache = containers.Map('KeyType', 'char', 'ValueType', 'any');

% ── Shared state ──────────────────────────────────────────────────────────────
cur_task = 1;
cur_idx  = min(10, numel(trial_indices{1}));

% ── Build UI ──────────────────────────────────────────────────────────────────
fig = uifigure('Name', sprintf('Example Trials — Bowser %s', DAY), ...
    'Position', [50 50 1400 620]);

gl = uigridlayout(fig, [2, 1], ...
    'RowHeight', {46, '1x'}, 'Padding', [6 6 6 6], 'RowSpacing', 4);

% Control bar: [dropdown] [◀] [▶] [N/M label] [success label] [spacer]
ctrl_gl = uigridlayout(gl, [1, 6], ...
    'ColumnWidth', {220, 44, 44, 110, 80, '1x'}, ...
    'Padding', [0 4 0 4], 'ColumnSpacing', 6);

dd       = uidropdown(ctrl_gl, 'Items', task_types, ...
               'ValueChangedFcn', @on_task_changed);
btn_prev = uibutton(ctrl_gl, 'Text', char(9664), 'ButtonPushedFcn', @on_prev);
btn_next = uibutton(ctrl_gl, 'Text', char(9654), 'ButtonPushedFcn', @on_next);
lbl_pos  = uilabel(ctrl_gl, 'Text', '', 'HorizontalAlignment', 'center', ...
               'FontWeight', 'bold', 'FontSize', 13);
lbl_succ = uilabel(ctrl_gl, 'Text', '', 'HorizontalAlignment', 'left', ...
               'FontWeight', 'bold', 'FontSize', 13);
uilabel(ctrl_gl, 'Text', '');  % spacer

% Plot area: spatial (1x) | time series (2x)
plot_gl = uigridlayout(gl, [1, 2], ...
    'ColumnWidth', {'1x', '2x'}, 'Padding', [0 0 0 0], 'ColumnSpacing', 8);
ax_sp   = uiaxes(plot_gl);
ax_time = uiaxes(plot_gl);

update_plot();

% ── Callbacks ─────────────────────────────────────────────────────────────────
    function on_task_changed(~, ~)
        cur_task = find(strcmp(task_types, dd.Value), 1);
        cur_idx  = min(10, numel(trial_indices{cur_task}));
        update_plot();
    end

    function on_prev(~, ~)
        if cur_idx > 1
            cur_idx = cur_idx - 1;
            update_plot();
        end
    end

    function on_next(~, ~)
        if cur_idx < numel(trial_indices{cur_task})
            cur_idx = cur_idx + 1;
            update_plot();
        end
    end

% ── Render one trial ──────────────────────────────────────────────────────────
    function update_plot()
        n     = numel(trial_indices{cur_task});
        tidx  = trial_indices{cur_task}(cur_idx);
        trial = T(tidx);

        % Navigation labels
        lbl_pos.Text = sprintf('%d / %d', cur_idx, n);
        if trial.Success == 1
            lbl_succ.Text      = 'SUCCESS';
            lbl_succ.FontColor = [0.10 0.50 0.10];
        else
            lbl_succ.Text      = 'FAIL';
            lbl_succ.FontColor = [0.75 0.10 0.10];
        end
        btn_prev.Enable = cur_idx > 1;
        btn_next.Enable = cur_idx < n;

        % Recreate axes each update — cla is unreliable on uiaxes with yyaxis
        delete(ax_sp);
        delete(ax_time);
        ax_sp             = uiaxes(plot_gl);
        ax_sp.Layout.Column = 1;
        ax_time             = uiaxes(plot_gl);
        ax_time.Layout.Column = 2;
        hold(ax_sp,   'on');
        hold(ax_time, 'on');

        start_on = double(trial.StartOn);
        duration = double(trial.End);

        if isnumeric(trial.Rec)
            rec_str = sprintf('%03d', trial.Rec);
        else
            rec_str = char(trial.Rec);
        end

        % Lazy-load binary rec data
        if ~isKey(eye_cache, rec_str)
            fpath = fullfile(DATA_ROOT, rec_str, sprintf('rec%s.lp.seye.dat', rec_str));
            fid   = fopen(fpath, 'r');
            raw   = fread(fid, Inf, 'float32=>double');
            fclose(fid);
            eye_cache(rec_str) = reshape(raw, 2, [])';
        end
        if ~isKey(hnd_cache, rec_str)
            fpath = fullfile(DATA_ROOT, rec_str, sprintf('rec%s.scaledhnd.dat', rec_str));
            fid   = fopen(fpath, 'r');
            raw   = fread(fid, Inf, 'float32=>double');
            fclose(fid);
            hnd_cache(rec_str) = reshape(raw, 2, [])';
        end

        eye_all = eye_cache(rec_str);
        hnd_all = hnd_cache(rec_str);

        i0      = max(1, round(start_on) + 1);
        i1      = min([round(start_on + duration), size(eye_all,1), size(hnd_all,1)]);
        eye_seg = eye_all(i0:i1, :);
        hnd_seg = hnd_all(i0:i1, :);
        t_ms    = (0 : size(eye_seg,1)-1)';

        on_screen = hnd_seg(:,1) > OFFSCREEN + 1;
        hnd_deg   = hnd_seg;
        hnd_deg(~on_screen, :) = NaN;

        % Target geometry
        tv = trial.TargetValues;  tc = trial.TargetConfigs;
        if iscell(tv) && ~isempty(tv), tv = tv{1}; end
        if iscell(tc) && ~isempty(tc), tc = tc{1}; end
        if ~isstruct(tv) || isempty(tv), tv = struct([]); end
        if ~isstruct(tc) || isempty(tc), tc = struct([]); end
        n_targs = numel(tv);

        if isfield(trial, 'ChosenTarget') && ~isnan(double(trial.ChosenTarget))
            selected_ti = double(trial.ChosenTarget);
        else
            selected_ti = -1;
        end

        % ── Spatial panel ─────────────────────────────────────────────────
        all_x = zeros(1, n_targs);  all_y = zeros(1, n_targs);  all_w = ones(1, n_targs);

        for ti = 1:n_targs
            x   = double(tv(ti).radius) * cosd(double(tv(ti).angle));
            y   = double(tv(ti).radius) * sind(double(tv(ti).angle));
            col = double(tv(ti).color) / 255;
            cfg = [];
            if numel(tc) >= ti;  cfg = tc(ti);
            elseif numel(tc) >= 1; cfg = tc(1); end
            win = 3;
            if ~isempty(cfg); win = double(cfg.window_size); end
            tw = double(tv(ti).width);  th = double(tv(ti).height);

            is_sel = (ti == selected_ti);
            if is_sel || selected_ti < 0
                face_alpha = 1.0;  edge_col = 'k';  win_col = col;  win_lw = 1.2;
            else
                faded = col + (1 - col) * 0.75;
                face_alpha = 0.35;  edge_col = faded;  win_col = faded;  win_lw = 0.7;
            end

            rectangle('Parent', ax_sp, 'Position', [x-tw/2, y-th/2, tw, th], ...
                'FaceColor', col, 'FaceAlpha', face_alpha, ...
                'EdgeColor', edge_col, 'LineWidth', 0.8);
            plot(ax_sp, x + win*cos(theta), y + win*sin(theta), '--', ...
                'Color', win_col, 'LineWidth', win_lw, 'HandleVisibility', 'off');
            text(ax_sp, x, y + win + 0.3, char(tv(ti).name), ...
                'FontSize', 6, 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'bottom', 'Color', win_col);

            all_x(ti) = x;  all_y(ti) = y;  all_w(ti) = win;
        end

        h_eye = plot(ax_sp, eye_seg(:,1), eye_seg(:,2), ...
            'Color', [0.27 0.51 0.71], 'LineWidth', 1.0, 'DisplayName', 'Eye');
        plot(ax_sp, eye_seg(1,1), eye_seg(1,2), 'o', ...
            'Color', [0.27 0.51 0.71], 'MarkerSize', 4, 'HandleVisibility', 'off');
        h_hnd = plot(ax_sp, hnd_deg(:,1), hnd_deg(:,2), ...
            'Color', [0.85 0.45 0.0], 'LineWidth', 1.0, 'DisplayName', 'Hand');
        first_on = find(on_screen, 1);
        if ~isempty(first_on)
            plot(ax_sp, hnd_deg(first_on,1), hnd_deg(first_on,2), 'o', ...
                'Color', [0.85 0.45 0.0], 'MarkerSize', 4, 'HandleVisibility', 'off');
        end

        if n_targs > 0
            margin = 3;
            xlo = min(all_x - all_w) - margin;  xhi = max(all_x + all_w) + margin;
            ylo = min(all_y - all_w) - margin;  yhi = max(all_y + all_w) + margin;
            cx = (xlo+xhi)/2;  cy = (ylo+yhi)/2;
            half = max((xhi-xlo)/2, (yhi-ylo)/2);
            xlim(ax_sp, [cx-half, cx+half]);
            ylim(ax_sp, [cy-half, cy+half]);
        end
        xline(ax_sp, 0, 'Color', 'k', 'LineWidth', 0.3, 'Alpha', 0.3, 'HandleVisibility', 'off');
        yline(ax_sp, 0, 'Color', 'k', 'LineWidth', 0.3, 'Alpha', 0.3, 'HandleVisibility', 'off');
        xlabel(ax_sp, 'H (deg)', 'FontSize', 8);
        ylabel(ax_sp, 'V (deg)', 'FontSize', 8);
        legend(ax_sp, [h_eye, h_hnd], {'Eye', 'Hand'}, 'FontSize', 7, 'Location', 'northeast');
        title(ax_sp, sprintf('%s\nrec%s, trial %d, %.0f ms', ...
            trial.PyTaskType, rec_str, trial.Trial, duration), ...
            'FontSize', 8, 'FontWeight', 'bold');

        % ── Time-series panel ─────────────────────────────────────────────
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

        yyaxis(ax_time, 'left');
        yls = ylim(ax_time);

        % Collect visible events then sort by time so stagger logic is order-aware
        ev_t = [];  ev_lbl = {};  ev_col = {};
        for ei = 1:size(event_defs, 1)
            fld = event_defs{ei,1};  label = event_defs{ei,2};  col = event_defs{ei,3};
            if isfield(trial, fld)
                val = double(trial.(fld));
                if ~isnan(val) && val > 0 && val <= duration
                    ev_t(end+1)   = val;
                    ev_lbl{end+1} = label;
                    ev_col{end+1} = col;
                end
            end
        end
        [ev_t, si] = sort(ev_t);
        ev_lbl = ev_lbl(si);  ev_col = ev_col(si);

        % Expand top of y-axis to give labels breathing room
        y_range = yls(2) - yls(1);
        ylim(ax_time, [yls(1), yls(2) + 0.30 * y_range]);
        yls = ylim(ax_time);

        % Three stagger levels; advance level when events are within MIN_GAP ms
        MIN_GAP  = 60;
        y_levels = yls(1) + [0.82, 0.62, 0.42] * (yls(2) - yls(1));
        lvl      = 1;
        last_t   = -inf;
        for ei = 1:numel(ev_t)
            if ev_t(ei) - last_t < MIN_GAP
                lvl = mod(lvl, numel(y_levels)) + 1;
            else
                lvl = 1;
            end
            xline(ax_time, ev_t(ei), '--', 'Color', ev_col{ei}, 'LineWidth', 1.0, ...
                'Alpha', 0.8, 'HandleVisibility', 'off');
            text(ax_time, ev_t(ei) + 2, y_levels(lvl), ev_lbl{ei}, ...
                'Rotation', 90, 'FontSize', 9, 'VerticalAlignment', 'top', ...
                'Color', ev_col{ei}, 'HorizontalAlignment', 'left', 'Clipping', 'on');
            last_t = ev_t(ei);
        end

        xlabel(ax_time, 'Time from trial start (ms)', 'FontSize', 8);
        title(ax_time, sprintf('Time series — %s', strrep(trial.PyTaskType, '_', ' ')), ...
            'FontSize', 8);
        legend(ax_time, [h1, h2, h3, h4], {'Eye H', 'Eye V', 'Hnd X', 'Hnd Y'}, ...
            'FontSize', 6, 'Location', 'northwest', 'NumColumns', 2);
    end

end
