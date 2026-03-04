%% validate_targets_260216.m
%
% Spatial validation of target layout and effector endpoints for Bowser 260216.
%
% Each panel shows one trial:
%   - All targets from TargetValues as colored squares at (radius, angle)
%   - Dashed acceptance-window circle (radius = window_size) around each target
%   - Selected-target highlight: bright white border at Events.ChosenTarget index
%   - Blue line / cyan star : raw eye H×V from StartAq → End, endpoint at SaccStop
%   - Orange dots / red star: raw hand X×Y (touch only), endpoint at ReachStop
%
% Rows = task type, columns = up to 3 example successful trials.
%
% Output: validate_targets_260216.png

clear; close all;
opengl software;                                 % force software renderer (works headless)
set(0, 'DefaultFigureInvertHardcopy', 'off');   % preserve dark backgrounds when saving

%% ── Constants ─────────────────────────────────────────────────────────────────
DAY        = '260216';
DATA_ROOT  = ['/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/' DAY];
OUT_DIR    = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/effectors';
RECS       = {'002','003','004','005','001'};   % rec001 eye corrupted, put last
N_PER_TYPE = 5;

% ── Hand calibration (hnd.dat → degrees) ──────────────────────────────────────
% scaledhnd.dat is double-calibrated and unusable.  Use hnd.dat directly.
% Empirically derived from delayed_reach_and_saccade touch endpoints vs target
% positions (recs 002-005).  Non-touch (0,0) maps to x≈-118, filtered by
% the existing x > -50 sentinel check downstream.
HND_CX =  2879.0;    % screen centre X in hnd.dat pixels
HND_CY =  1630.0;    % screen centre Y in hnd.dat pixels
HND_SX = -0.041;     % deg/pixel  (touchscreen X is mirrored: pixel right = visual left)
HND_SY = -0.022;     % deg/pixel  (Y_pix down = visual down)

TASK_TYPES_WANT = {
    'delayed_saccade'
    'delayed_saccade_touch'
    'delayed_reach_and_saccade'
    'simple_saccade_touch_task'
    'simple_touch_task'
    % 'simple_touch_and_look_task'  % not run on 260216
};

% Simple tasks never have a Go event (Go = NaN by design); skip go_t filter for them
SIMPLE_TASKS = {'simple_touch_task','simple_saccade_touch_task','simple_touch_and_look_task'};
n_types = length(TASK_TYPES_WANT);

% Tasks that require hand touch — only select trials where touch is confirmed
TOUCH_TASKS = {'delayed_saccade_touch','delayed_reach_and_saccade',...
               'simple_saccade_touch_task','simple_touch_task'};

%% ── Pre-load raw binary data per rec ─────────────────────────────────────────
fprintf('Loading raw data...\n');
raw_eye = cell(length(RECS), 1);   % raw_eye{ri} = N×2 single [H, V]
raw_hnd = cell(length(RECS), 1);   % raw_hnd{ri} = N×2 single [X, Y]

for ri = 1:length(RECS)
    rec  = RECS{ri};
    pref = fullfile(DATA_ROOT, rec, ['rec' rec]);

    % Eye: already in degrees
    eye_path = [pref '.lp.seye.dat'];
    if exist(eye_path, 'file')
        fid = fopen(eye_path, 'rb');
        d   = fread(fid, Inf, '*float32');
        fclose(fid);
        raw_eye{ri} = reshape(d, 2, [])';   % N×2
    end

    % Hand: use hnd.dat (raw pixel coords), convert to degrees on load.
    % scaledhnd.dat is double-calibrated and unusable for this session.
    % Non-touch frames are exactly (0,0) in hnd.dat.  With HND_SX < 0 they
    % would calibrate to +118 deg (passing the x > -50 filter), so we
    % detect non-touch in raw pixel space first and write -100 sentinel.
    hnd_path = [pref '.hnd.dat'];
    if exist(hnd_path, 'file')
        fid = fopen(hnd_path, 'rb');
        d   = fread(fid, Inf, '*float32');
        fclose(fid);
        hnd_raw  = reshape(d, 2, [])';        % N×2  [X_pix, Y_pix]
        no_touch = (hnd_raw(:,1) == 0) & (hnd_raw(:,2) == 0);
        hnd_deg  = [(hnd_raw(:,1) - HND_CX) * HND_SX, ...
                    (hnd_raw(:,2) - HND_CY) * HND_SY];
        hnd_deg(no_touch, 1) = -100;          % restore sentinel for x > -50 check
        raw_hnd{ri} = hnd_deg;                % N×2  [deg_x, deg_y]
    end
end

%% ── Collect N_PER_TYPE successful trials per task type ───────────────────────
collected = cell(n_types, 1);
for ti = 1:n_types
    collected{ti} = {};
end

for ri = 1:length(RECS)
    rec     = RECS{ri};
    pref    = fullfile(DATA_ROOT, rec, ['rec' rec]);
    ev_path = [pref '.Events.mat'];
    if ~exist(ev_path, 'file'), continue; end

    load(ev_path, 'Events');
    E = Events;

    n_trials   = numel(E.Trial);
    success    = logical(E.Success(:));
    go_t        = double(E.Go(:));
    end_t       = double(E.End(:));
    start_on_t  = double(E.StartOn(:));
    start_aq_t  = double(E.StartAq(:));
    reach_stop = double(E.ReachStop(:));
    sacc_stop  = double(E.SaccStop(:));
    etl        = double(E.EyeTargetLocation);   % N×2
    chosen_target_idx = double(E.ChosenTarget(:));  % selected_target_id + 1 (1-based, all tasks)

    eye_data = raw_eye{ri};
    hnd_data = raw_hnd{ri};

    for ti = 1:n_types
        if length(collected{ti}) >= N_PER_TYPE, continue; end
        tt = TASK_TYPES_WANT{ti};

        % Collect successful candidates for this task type.
        % Simple tasks have Go=NaN by design — don't filter on go_t for them.
        is_simple = any(strcmp(tt, SIMPLE_TASKS));
        type_mask = arrayfun(@(t) strcmp(char(E.PyTaskType{t}), tt), (1:n_trials)');
        if is_simple
            cands = find(success & type_mask);
        else
            cands = find(success & ~isnan(go_t) & type_mask);
        end

        % For delayed_reach_and_saccade: require median touch within target window.
        % For other touch tasks: require any touch in the trial window.
        is_reach_task = strcmp(tt, 'delayed_reach_and_saccade');
        is_touch_task = any(strcmp(tt, TOUCH_TASKS));
        if (is_reach_task || is_touch_task) && ~isempty(hnd_data)
            keep = false(length(cands),1);
            for ci = 1:length(cands)
                t    = cands(ci);
                tpts = get_touch(t, hnd_data, go_t, start_on_t, end_t, start_aq_t);
                if isempty(tpts), continue; end
                if is_reach_task
                    % Median touch must be within window_size of chosen target
                    cidx = chosen_target_idx(t);  % ChosenTarget: 1-based for all tasks
                    if isnan(cidx), continue; end
                    tv_t = E.TargetValues{t};
                    targ = tv_t(cidx);
                    ang  = double(targ.angle); rad = double(targ.radius);
                    tx   = rad * cosd(ang);    ty  = rad * sind(ang);
                    win  = double(targ.window_size);
                    med_x = median(tpts(:,1));  med_y = median(tpts(:,2));
                    keep(ci) = sqrt((med_x-tx)^2 + (med_y-ty)^2) < win;
                else
                    keep(ci) = true;   % any touch suffices
                end
            end
            cands = cands(keep);
        end

        for ci = 1:length(cands)
            if length(collected{ti}) >= N_PER_TYPE, break; end
            t = cands(ci);

            tv   = E.TargetValues{t};   % struct array
            % ChosenTarget = selected_target_id + 1 (1-based) for all tasks
            cidx = chosen_target_idx(t);
            if isnan(cidx), cidx = []; end

            % Eye trace: StartAq → End
            eye_trace = [];
            if ~isempty(eye_data) && ~isnan(end_t(t))
                if ~isnan(start_aq_t(t))
                    i0 = max(1, round(start_aq_t(t)) + 1);
                elseif ~isnan(start_on_t(t))
                    i0 = max(1, round(start_on_t(t)) + 1);
                else
                    i0 = max(1, round(go_t(t)) - 1500 + 1);
                end
                i1 = min(size(eye_data,1), round(end_t(t)));
                if i0 <= i1
                    eye_trace = double(eye_data(i0:i1, :));
                end
            end

            % Eye endpoint: raw eye at SaccStop; fallback to EyeTargetLocation
            eye_ep = [];
            if ~isempty(eye_data) && ~isnan(sacc_stop(t))
                i_s = round(sacc_stop(t)) + 1;
                if i_s >= 1 && i_s <= size(eye_data,1)
                    eye_ep = double(eye_data(i_s, :));
                end
            end
            if isempty(eye_ep) && ~any(isnan(etl(t,:)))
                eye_ep = etl(t,:);
            end

            % Hand trace: StartAq → End
            hand_trace = [];
            if ~isempty(hnd_data) && ~isnan(end_t(t))
                if ~isnan(start_aq_t(t))
                    i0 = max(1, round(start_aq_t(t)) + 1);
                elseif ~isnan(start_on_t(t))
                    i0 = max(1, round(start_on_t(t)) + 1);
                else
                    i0 = max(1, round(go_t(t)) - 1500 + 1);
                end
                i1 = min(size(hnd_data,1), round(end_t(t)));
                if i0 <= i1
                    hand_trace = double(hnd_data(i0:i1, :));
                end
            end

            % Reach endpoint: raw hand at ReachStop (landing position)
            reach_ep = [];
            if ~isempty(hnd_data) && ~isnan(reach_stop(t))
                i_r = round(reach_stop(t)) + 1;
                if i_r >= 1 && i_r <= size(hnd_data,1) && hnd_data(i_r,1) > -50
                    reach_ep = double(hnd_data(i_r,:));
                end
            end

            info.rec            = rec;
            info.trial          = double(E.Trial(t));
            info.ttype          = tt;
            info.success        = true;
            info.target_values  = tv;
            info.chosen_idx     = cidx;
            info.eye_trace      = eye_trace;
            info.eye_endpoint   = eye_ep;
            info.hand_trace     = hand_trace;
            info.reach_endpoint = reach_ep;

            collected{ti}{end+1} = info;
            clear info;
        end
    end
end

%% ── Assemble figure ────────────────────────────────────────────────────────────
types_present = {};
type_data     = {};
for ti = 1:n_types
    if ~isempty(collected{ti})
        types_present{end+1} = TASK_TYPES_WANT{ti};
        type_data{end+1}     = collected{ti};
    end
end

n_rows = length(types_present);
n_cols = N_PER_TYPE;
px_w   = n_cols * 300;
px_h   = n_rows * 300 + 80;   % extra room for legend/title

fig = figure('Color', [0.067 0.067 0.067],...
             'Units','pixels',...
             'Position',[0 0 px_w px_h]);

for ri = 1:n_rows
    tt    = types_present{ri};
    tdata = type_data{ri};

    for ci = 1:n_cols
        ax = subplot(n_rows, n_cols, (ri-1)*n_cols + ci);

        if ci <= length(tdata)
            draw_trial_panel(ax, tdata{ci});
        else
            set(ax, 'Color',[0.067 0.067 0.067], 'Visible','off');
        end

        if ci == 1
            ylabel(ax, {strrep(tt,'_',' '), '', 'V (deg)'},...
                   'FontSize',6, 'Color',[0.67 0.67 0.67]);
        else
            ylabel(ax, '');
        end
        if ri == n_rows
            xlabel(ax, 'H (deg)', 'FontSize',6, 'Color',[0.67 0.67 0.67]);
        else
            xlabel(ax, '');
        end
    end
end

% Supertitle
ha = axes('Parent',fig,...
          'Position',[0 0 1 1],...
          'HitTest','off',...
          'Color','none',...
          'XColor','none',...
          'YColor','none');
axis(ha,'off');
text(ha, 0.5, 0.998,...
     ['Target & Effector Validation — Bowser ' DAY],...
     'HorizontalAlignment','center', 'VerticalAlignment','top',...
     'FontSize',13, 'FontWeight','bold', 'Color','white', 'Units','normalized');

% Legend at bottom
lg = axes('Parent',fig, 'Position',[0.02 0.002 0.96 0.03]);
lg_str = ['cyan * = eye endpoint (SaccStop)  |  blue = eye trace (StartAq → End)  |  '...
          'red * = hand endpoint (ReachStop)  |  orange = hand trace (touch only)  |  '...
          'dashed circle = acceptance window  |  white border = presented target'];
text(lg, 0.5, 0.5, lg_str,...
     'HorizontalAlignment','center', 'VerticalAlignment','middle',...
     'FontSize',6.5, 'Color','white', 'Units','normalized');

% Save — capture rendered pixels directly (bypasses InvertHardcopy)
out_path = fullfile(OUT_DIR, ['validate_targets_' DAY '_matlab.png']);
drawnow;
exportgraphics(fig, out_path, ...
    'BackgroundColor','current', ...
    'Resolution',300);
fprintf('Saved: %s\n', out_path);
%close(fig);


%% ── Local functions ───────────────────────────────────────────────────────────

function draw_trial_panel(ax, info)
% Render one trial panel: targets, eye trace, hand trace.
    theta = linspace(0, 2*pi, 200);

    hold(ax, 'on');
    set(ax,...
        'Color',           [0.094 0.094 0.094],...
        'DataAspectRatio', [1 1 1],...
        'XLim',            [-18 18],...
        'YLim',            [-18 18],...
        'XColor',          [0.53 0.53 0.53],...
        'YColor',          [0.53 0.53 0.53],...
        'FontSize',        5,...
        'Box',             'on');


    tv         = info.target_values;
    chosen_idx = info.chosen_idx;

    % Draw all targets from TargetValues
    for i = 1:length(tv)
        a   = double(tv(i).angle) * pi / 180;
        x   = double(tv(i).radius) * cos(a);
        y   = double(tv(i).radius) * sin(a);
        clr = min(max(double(tv(i).color(:)') / 255.0, 0), 1);   % 1×3 RGB
        sz  = double(tv(i).width);
        win = double(tv(i).window_size);
        is_chosen = ~isempty(chosen_idx) && (i == chosen_idx);   % cidx = ChosenTarget (1-based)

        if is_chosen
            fc_alpha = 0.95;
            ec_clr   = [1 1 1];
            ec_lw    = 1.2;
            win_alpha = 0.70;
            win_lw    = 1.1;
        else
            fc_alpha  = 0.35;
            ec_clr    = clr;          % no border: set same color as face
            ec_lw     = 0.001;        % effectively invisible
            win_alpha = 0.25;
            win_lw    = 0.6;
        end

        % Square target body
        px = [x-sz/2, x+sz/2, x+sz/2, x-sz/2, x-sz/2];
        py = [y-sz/2, y-sz/2, y+sz/2, y+sz/2, y-sz/2];
        fill(ax, px, py, clr,...
             'FaceAlpha', fc_alpha,...
             'EdgeColor', ec_clr,...
             'LineWidth', ec_lw);

        % Acceptance window (dashed circle)
        h_win = plot(ax,...
                     x + win*cos(theta), y + win*sin(theta), '--',...
                     'Color', clr, 'LineWidth', win_lw);
        try
            h_win.Color(4) = win_alpha;   % RGBA alpha (R2014b+)
        catch
        end

        % Label for fixation target and chosen target
        if is_chosen || double(tv(i).radius) == 0
            lbl_clr = min(clr * 1.4, [1 1 1]);
            text(ax, x, y + win + 0.4, char(tv(i).name),...
                 'HorizontalAlignment', 'center',...
                 'VerticalAlignment',   'bottom',...
                 'FontSize', 5, 'Color', lbl_clr);
        end
    end

    % ── Eye trajectory ─────────────────────────────────────────────────────────
    et = info.eye_trace;
    if ~isempty(et) && size(et,1) > 1
        good = abs(et(:,1)) < 40 & abs(et(:,2)) < 40;
        if sum(good) > 1
            h_et = plot(ax, et(good,1), et(good,2), '-',...
                        'Color', [0.427 0.784 0.910], 'LineWidth', 2.0);
            try, h_et.Color(4) = 0.85; catch, end
        end
    end

    ep = info.eye_endpoint;
    if ~isempty(ep) && ~any(isnan(ep))
        plot(ax, ep(1), ep(2), '*',...
             'Color',           [0 0.93 1.0],...
             'MarkerSize',       10,...
             'LineWidth',        0.6,...
             'MarkerEdgeColor', 'white');
    end

    % ── Hand trajectory ────────────────────────────────────────────────────────
    ht = info.hand_trace;
    if ~isempty(ht)
        touch = ht(:,1) > -50;
        if sum(touch) > 0
            % Marker diameter = 1/5 target width (3 deg), converted to points
            old_units = ax.Units;
            ax.Units = 'points';
            ms_hand = max(1.5, 3.0 / 2.0 * ax.Position(3) / diff(ax.XLim));
            ax.Units = old_units;
            h_ht = plot(ax, ht(touch,1), ht(touch,2), 'o',...
                        'MarkerFaceColor', [1 0.6 0.33],...
                        'MarkerEdgeColor', 'none',...
                        'MarkerSize', ms_hand);
            try, h_ht.MarkerFaceAlpha = 0.90; catch, end
        end
    end

    rp = info.reach_endpoint;
    % For delayed_saccade_touch the hand never reaches the peripheral — ReachStop marks
    % liftoff from the start target, not a reach endpoint.  Suppress the star.
    if ~isempty(rp) && ~any(isnan(rp)) && ~strcmp(info.ttype, 'delayed_saccade_touch')
        plot(ax, rp(1), rp(2), '*',...
             'Color',           [1 0.2 0.2],...
             'MarkerSize',       10,...
             'LineWidth',        0.6,...
             'MarkerEdgeColor', 'white');
    end

    if info.success
        succ_str = '+';
    else
        succ_str = 'x';
    end
    title(ax, sprintf('rec%s  t%d  %s', info.rec, info.trial, succ_str),...
          'FontSize',6, 'Color',[0.8 0.8 0.8]);

    hold(ax, 'off');
end

function tpts = get_touch(t_idx, hdata, go_t, start_on_t, end_t, start_aq_t)
% Return touch samples (Nx2) in the StartAq→End window, or empty.
    tpts = [];
    if isempty(hdata), return; end
    if isnan(end_t(t_idx)), return; end
    if ~isnan(start_aq_t(t_idx))
        i0 = max(1, round(start_aq_t(t_idx)) + 1);
    elseif ~isnan(start_on_t(t_idx))
        i0 = max(1, round(start_on_t(t_idx)) + 1);
    else
        i0 = max(1, round(go_t(t_idx)) - 1500 + 1);
    end
    i1 = min(size(hdata,1), round(end_t(t_idx)));
    if i0 > i1, return; end
    seg  = hdata(i0:i1, :);
    tpts = seg(seg(:,1) > -50, :);
end
