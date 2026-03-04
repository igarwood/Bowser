% analyze_effectors_260216.m
% Effector analysis for Bowser AlexRig — Day 260216
% Recs 001–005: eye traces, saccades, hand touches, combined summary.
%
% Figures saved to:
%   effectors_260216_eye.png
%   effectors_260216_hand.png
%   effectors_260216_combined.png

clear; close all;

DAY      = '260216';
DATA_ROOT = ['/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/' DAY '/'];
OUT_DIR  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/effectors/';
RECS     = {'001','002','003','004','005'};
FS       = 1000;  % Hz

TASK_COLORS = struct(...
    'delayed_saccade',           [0.12 0.47 0.71], ...
    'delayed_saccade_touch',     [1.00 0.50 0.05], ...
    'delayed_reach_and_saccade', [0.17 0.63 0.17], ...
    'simple_saccade_touch_task', [0.84 0.15 0.16], ...
    'other',                     [0.58 0.40 0.74]);

% ── Load all recs ────────────────────────────────────────────────────────────
nR = length(RECS);
D  = struct();

for ri = 1:nR
    rec     = RECS{ri};
    rec_dir = fullfile(DATA_ROOT, rec);
    pref    = fullfile(rec_dir, ['rec' rec]);

    % Events
    ev_mat = load([pref '.Events.mat']);
    E = ev_mat.Events;

    % Eye
    fid = fopen([pref '.lp.seye.dat'], 'r');
    raw = fread(fid, Inf, 'single');
    fclose(fid);
    eye_data = reshape(raw, 2, [])';  % (N, 2)  H, V  in degrees

    % Hand
    fid = fopen([pref '.scaledhnd.dat'], 'r');
    raw = fread(fid, Inf, 'single');
    fclose(fid);
    hnd_data = reshape(raw, 2, [])';  % (M, 2)  X, Y

    % Scalar event vectors (ms)
    trial       = double(E.Trial(:));
    success     = logical(E.Success(:));
    go          = double(E.Go(:));
    start_trial = double(E.StartTrial(:));
    sacc_start  = double(E.SaccStart(:));
    sacc_stop   = double(E.SaccStop(:));
    reach_start = double(E.ReachStart(:));
    reach_stop  = double(E.ReachStop(:));
    etl         = double(E.EyeTargetLocation);    % (N, 2)
    htl         = double(E.HandTargetLocation);   % (N, 2)

    % Task types — cell array of strings
    raw_tt = E.PyTaskType;
    if iscell(raw_tt)
        if size(raw_tt, 1) == 1
            raw_tt = raw_tt';  % ensure column
        end
        ttypes = cellfun(@(x) char(x), raw_tt, 'UniformOutput', false);
    else
        ttypes = repmat({''}, length(trial), 1);
    end

    D(ri).rec        = rec;
    D(ri).eye        = eye_data;
    D(ri).hnd        = hnd_data;
    D(ri).trial      = trial;
    D(ri).success    = success;
    D(ri).go         = go;
    D(ri).start_trial= start_trial;
    D(ri).sacc_start = sacc_start;
    D(ri).sacc_stop  = sacc_stop;
    D(ri).reach_start= reach_start;
    D(ri).reach_stop = reach_stop;
    D(ri).etl        = etl;
    D(ri).htl        = htl;
    D(ri).ttypes     = ttypes;
end

% ── Helper: task color ───────────────────────────────────────────────────────
function col = task_color(ttype, TASK_COLORS)
    ttype = strrep(ttype, ' ', '_');
    if isfield(TASK_COLORS, ttype)
        col = TASK_COLORS.(ttype);
    else
        col = TASK_COLORS.other;
    end
end

% ── Helper: eye window ────────────────────────────────────────────────────────
function [t_ax, h, v] = eye_window(eye, t_event_ms, t_pre, t_post)
    i_center = round(t_event_ms);
    i_start  = i_center - t_pre;
    i_end    = i_center + t_post;
    t_ax = []; h = []; v = [];
    if i_start < 1 || i_end > size(eye, 1)
        return;
    end
    t_ax = (-t_pre : t_post-1)';
    h    = eye(i_start:i_end-1, 1);
    v    = eye(i_start:i_end-1, 2);
end

% ── Helper: is_touch (X > 0 = touching) ─────────────────────────────────────
function m = is_touch(hnd)
    m = hnd(:, 1) > 0;
end

% ═════════════════════════════════════════════════════════════════════════════
%  FIGURE 1 — EYE OVERVIEW
% ═════════════════════════════════════════════════════════════════════════════
fig1 = figure( 'Position', [0 0 250*nR 800]);
sgtitle(sprintf('Eye Analysis — Bowser %s', DAY), 'FontSize', 13, 'FontWeight', 'bold');

for ri = 1:nR
    d   = D(ri);
    eye = d.eye;
    t_eye = (0 : size(eye, 1) - 1) / FS;  % seconds

    % Panel 1: Full-session trace (downsampled 10x)
    subplot(4, nR, (0)*nR + ri);
    ds = 10;
    plot(t_eye(1:ds:end), eye(1:ds:end, 1), 'Color', [0.27 0.51 0.71], 'LineWidth', 0.4);
    hold on;
    plot(t_eye(1:ds:end), eye(1:ds:end, 2), 'Color', [0.84 0.38 0.38], 'LineWidth', 0.4);
    ylim([-50 50]);
    n_ok = sum(d.success);
    n_tr = length(d.trial);
    title(sprintf('rec%s\n%d trials, %d succ (%.0f%%)', d.rec, n_tr, n_ok, 100*n_ok/max(n_tr,1)), 'FontSize', 8);
    if ri == 1; ylabel('Pos (deg)'); xlabel('Time (s)'); end
    legend({'H','V'}, 'FontSize', 6, 'Location', 'northeast');

    % Panel 2: Trial-aligned eye H (Go-aligned)
    subplot(4, nR, (1)*nR + ri);
    valid_go = find(~isnan(d.go));
    plotted = 0;
    for ti = valid_go(1:min(80, end))'
        [t_ax, h, ~] = eye_window(eye, d.go(ti), 200, 500);
        if isempty(t_ax); continue; end
        col = task_color(d.ttypes{ti}, TASK_COLORS);
        plot(t_ax, h, 'Color', [col 0.35], 'LineWidth', 0.5);
        hold on;
        plotted = plotted + 1;
    end
    xline(0, 'k--', 'LineWidth', 0.8);
    ylim([-30 30]);
    title(sprintf('%d trials aligned', plotted), 'FontSize', 8);
    if ri == 1; ylabel('Eye H (deg)'); xlabel('Time from Go (ms)'); end

    % Panel 3: Saccade endpoint scatter
    subplot(4, nR, (2)*nR + ri);
    etl_valid = d.etl(~isnan(d.etl(:,1)), :);
    if ~isempty(etl_valid)
        scatter(etl_valid(:,1), etl_valid(:,2), 20, [0.27 0.51 0.71], 'filled', 'MarkerFaceAlpha', 0.5);
        hold on;
        % Saccade endpoints
        valid_ss = find(~isnan(d.sacc_stop));
        for ti = valid_ss'
            i_stop = round(d.sacc_stop(ti));
            if i_stop >= 1 && i_stop <= size(eye, 1)
                scatter(eye(i_stop, 1), eye(i_stop, 2), 8, [0.84 0.15 0.16], 'filled', 'MarkerFaceAlpha', 0.4);
            end
        end
    end
    xlim([-25 25]); ylim([-25 30]);
    title('Saccade endpoints', 'FontSize', 8);
    if ri == 1; xlabel('H (deg)'); ylabel('V (deg)'); end

    % Panel 4: Eye velocity profile around SaccStart
    subplot(4, nR, (3)*nR + ri);
    vel_all = [];
    valid_ss = find(~isnan(d.sacc_start));
    for ti = valid_ss(1:min(60, end))'
        [t_ax, h, v] = eye_window(eye, d.sacc_start(ti), 100, 300);
        if isempty(t_ax); continue; end
        vel = sqrt(gradient(h).^2 + gradient(v).^2) * FS;
        if isempty(vel_all)
            vel_all = zeros(length(vel), 0);
        end
        if length(vel) == size(vel_all, 1) || isempty(vel_all)
            vel_all(:, end+1) = vel;
        end
    end
    if ~isempty(vel_all)
        t_ax = (-100:299)';
        m_vel = mean(vel_all, 2, 'omitnan');
        s_vel = std(vel_all, 0, 2, 'omitnan');
        fill([t_ax; flipud(t_ax)], [m_vel+s_vel; flipud(m_vel-s_vel)], ...
             [0.27 0.51 0.71], 'FaceAlpha', 0.3, 'EdgeColor', 'none');
        hold on;
        plot(t_ax, m_vel, 'Color', [0.27 0.51 0.71], 'LineWidth', 1.5);
    end
    xline(0, 'k--', 'LineWidth', 0.8);
    title(sprintf('%d sacc traces', size(vel_all, 2)), 'FontSize', 8);
    if ri == 1; ylabel('Velocity (deg/s)'); xlabel('Time from SaccStart (ms)'); end
end

saveas(fig1, fullfile(OUT_DIR, sprintf('effectors_%s_eye.png', DAY)));
fprintf('Saved: effectors_%s_eye.png\n', DAY);

% ═════════════════════════════════════════════════════════════════════════════
%  FIGURE 2 — HAND OVERVIEW
% ═════════════════════════════════════════════════════════════════════════════
fig2 = figure('Position', [0 0 250*nR 800]);
sgtitle(sprintf('Hand Analysis — Bowser %s', DAY), 'FontSize', 13, 'FontWeight', 'bold');

for ri = 1:nR
    d   = D(ri);
    hnd = d.hnd;
    touch = is_touch(hnd);
    t_hnd = (0 : size(hnd,1)-1) / FS;

    % Panel 1: Touch timeline
    subplot(4, nR, (0)*nR + ri);
    ds = 5;
    area(t_hnd(1:ds:end), double(touch(1:ds:end)), 'FaceColor', [1 0.5 0.05], 'FaceAlpha', 0.7, 'EdgeColor', 'none');
    ylim([-0.1 1.3]);
    n_touch = sum(touch) / FS;
    title(sprintf('rec%s\nTouch %.1fs / %.1fs', d.rec, n_touch, length(hnd)/FS), 'FontSize', 8);
    if ri == 1; ylabel('Touch'); xlabel('Time (s)'); end

    % Panel 2: Reach-aligned hand X traces
    subplot(4, nR, (1)*nR + ri);
    valid_rs = find(~isnan(d.reach_start));
    plotted = 0;
    for ti = valid_rs(1:min(80, end))'
        i_c = round(d.reach_start(ti));
        t_pre = 100; t_post = 400;
        i_s = i_c - t_pre;
        i_e = i_c + t_post - 1;
        if i_s < 1 || i_e > size(hnd, 1); continue; end
        seg = hnd(i_s:i_e, :);
        if sum(touch(i_s:i_e)) < 10; continue; end
        t_ax = (-t_pre : t_post-1)';
        col = task_color(d.ttypes{ti}, TASK_COLORS);
        plot(t_ax, seg(:,1), 'Color', [col 0.35], 'LineWidth', 0.5);
        hold on;
        plotted = plotted + 1;
    end
    xline(0, 'k--', 'LineWidth', 0.8);
    title(sprintf('%d reach traces', plotted), 'FontSize', 8);
    if ri == 1; ylabel('Hand X (units)'); xlabel('Time from ReachStart (ms)'); end

    % Panel 3: Touch position scatter
    subplot(4, nR, (2)*nR + ri);
    tx = hnd(touch, 1);
    ty = hnd(touch, 2);
    if ~isempty(tx)
        n_plot = min(2000, length(tx));
        idx = randperm(length(tx), n_plot);
        scatter(tx(idx), ty(idx), 4, [1 0.5 0.05], 'filled', 'MarkerFaceAlpha', 0.3);
    end
    title('Touch positions', 'FontSize', 8);
    if ri == 1; xlabel('X (units)'); ylabel('Y (units)'); end

    % Panel 4: Reach speed profiles
    subplot(4, nR, (3)*nR + ri);
    spd_all = [];
    for ti = valid_rs(1:min(60, end))'
        i_c = round(d.reach_start(ti));
        t_pre = 100; t_post = 400;
        i_s = i_c - t_pre;
        i_e = i_c + t_post - 1;
        if i_s < 1 || i_e > size(hnd, 1); continue; end
        seg = hnd(i_s:i_e, :);
        if sum(touch(i_s:i_e)) < 20; continue; end
        vx = gradient(seg(:,1)) * FS;
        vy = gradient(seg(:,2)) * FS;
        spd = sqrt(vx.^2 + vy.^2);
        if isempty(spd_all)
            spd_all = zeros(length(spd), 0);
        end
        if length(spd) == size(spd_all, 1) || isempty(spd_all)
            spd_all(:, end+1) = spd;
        end
    end
    if ~isempty(spd_all)
        t_ax = (-100 : t_post-1)';
        m_sp = mean(spd_all, 2, 'omitnan');
        s_sp = std(spd_all, 0, 2, 'omitnan');
        fill([t_ax; flipud(t_ax)], [m_sp+s_sp; flipud(m_sp-s_sp)], ...
             [1 0.5 0.05], 'FaceAlpha', 0.3, 'EdgeColor', 'none');
        hold on;
        plot(t_ax, m_sp, 'Color', [1 0.5 0.05], 'LineWidth', 1.5);
    end
    xline(0, 'k--', 'LineWidth', 0.8);
    title(sprintf('%d speed traces', size(spd_all, 2)), 'FontSize', 8);
    if ri == 1; ylabel('Speed (units/s)'); xlabel('Time from ReachStart (ms)'); end
end

saveas(fig2, fullfile(OUT_DIR, sprintf('effectors_%s_hand.png', DAY)));
fprintf('Saved: effectors_%s_hand.png\n', DAY);

% ═════════════════════════════════════════════════════════════════════════════
%  FIGURE 3 — COMBINED SUMMARY
% ═════════════════════════════════════════════════════════════════════════════
fig3 = figure('Visible', 'off', 'Position', [0 0 1400 900]);
sgtitle(sprintf('Combined Effector Summary — Bowser %s', DAY), 'FontSize', 13, 'FontWeight', 'bold');

% 3a: Per-rec trial count and success
subplot(3, 3, 1);
n_trials  = arrayfun(@(x) length(x.trial), D);
n_success = arrayfun(@(x) sum(x.success), D);
x = 1:nR;
bar(x, n_trials, 'FaceColor', [0.8 0.8 0.8]);
hold on;
bar(x, n_success, 'FaceColor', [0.18 0.63 0.18], 'FaceAlpha', 0.85);
set(gca, 'XTick', 1:nR, 'XTickLabel', cellfun(@(r) ['rec' r], RECS, 'UniformOutput', false));
ylabel('Trial count'); title('Trials per rec');
legend({'Total','Success'}, 'FontSize', 8);

% 3b: Success rate by task type
subplot(3, 3, 2);
% Collect task types across all recs
all_ttypes = {};
for ri = 1:nR
    all_ttypes = union(all_ttypes, D(ri).ttypes);
end
tt_names  = all_ttypes;
tt_total  = zeros(1, length(tt_names));
tt_ok     = zeros(1, length(tt_names));
for ri = 1:nR
    for ti = 1:length(D(ri).trial)
        ttype = D(ri).ttypes{ti};
        idx   = find(strcmp(tt_names, ttype));
        if ~isempty(idx)
            tt_total(idx) = tt_total(idx) + 1;
            tt_ok(idx)    = tt_ok(idx) + D(ri).success(ti);
        end
    end
end
tt_rates = 100 * tt_ok ./ max(tt_total, 1);
tt_cols  = zeros(length(tt_names), 3);
for ii = 1:length(tt_names)
    tt_cols(ii,:) = task_color(tt_names{ii}, TASK_COLORS);
end
barh(1:length(tt_names), tt_rates, 'FaceColor', 'flat', 'CData', tt_cols);
set(gca, 'YTick', 1:length(tt_names), ...
         'YTickLabel', strrep(tt_names, '_', ' '), 'FontSize', 7);
xlabel('Success rate (%)'); title('Success by task type');
xlim([0 110]);
for ii = 1:length(tt_names)
    text(tt_rates(ii)+1, ii, sprintf('%.0f%% (n=%d)', tt_rates(ii), tt_total(ii)), ...
         'VerticalAlignment', 'middle', 'FontSize', 7);
end

% 3c: Saccade RT histogram
subplot(3, 3, 3);
all_srt = [];
for ri = 1:nR
    rt = D(ri).sacc_start - D(ri).go;
    all_srt = [all_srt; rt(~isnan(rt) & rt > -500 & rt < 2000)];
end
if ~isempty(all_srt)
    histogram(all_srt, 'BinEdges', -200:20:1200, 'FaceColor', [0.27 0.51 0.71], 'EdgeColor', 'none');
    xline(median(all_srt), 'k--', 'LineWidth', 1.5);
    legend({sprintf('Median: %.0f ms', median(all_srt))}, 'FontSize', 8);
end
xlabel('Saccade RT (ms)'); ylabel('Count'); title('Saccade latency');

% 3d: Reach RT histogram
subplot(3, 3, 4);
all_rrt = [];
for ri = 1:nR
    rt = D(ri).reach_start - D(ri).go;
    all_rrt = [all_rrt; rt(~isnan(rt) & rt > -1000 & rt < 3000)];
end
if ~isempty(all_rrt)
    histogram(all_rrt, 'BinEdges', -500:25:1500, 'FaceColor', [1 0.5 0.05], 'EdgeColor', 'none');
    xline(median(all_rrt), 'k--', 'LineWidth', 1.5);
    legend({sprintf('Median: %.0f ms', median(all_rrt))}, 'FontSize', 8);
end
xlabel('Reach RT (ms)'); ylabel('Count'); title('Reach latency');

% 3e: Saccade vs Reach latency scatter
subplot(3, 3, 5);
hold on;
for ri = 1:nR
    srt = D(ri).sacc_start - D(ri).go;
    rrt = D(ri).reach_start - D(ri).go;
    both = ~isnan(srt) & ~isnan(rrt);
    if sum(both) > 0
        idx = find(both);
        for ti = idx'
            col = task_color(D(ri).ttypes{ti}, TASK_COLORS);
            scatter(srt(ti), rrt(ti), 20, col, 'filled', 'MarkerFaceAlpha', 0.5);
        end
    end
end
line([-300 1200], [-300 1200], 'Color', 'k', 'LineStyle', '--', 'LineWidth', 0.8);
xlabel('Saccade RT (ms)'); ylabel('Reach RT (ms)');
title('Saccade vs Reach latency');
xlim([-300 1200]); ylim([-600 1500]);

% 3f: Eye target scatter
subplot(3, 3, 6);
hold on;
for ri = 1:nR
    etl   = D(ri).etl;
    succ  = D(ri).success;
    valid = ~isnan(etl(:,1));
    scatter(etl(valid & succ, 1), etl(valid & succ, 2), 15, [0.18 0.63 0.18], 'filled', 'MarkerFaceAlpha', 0.4);
    scatter(etl(valid & ~succ, 1), etl(valid & ~succ, 2), 15, [0.84 0.15 0.16], 'filled', 'MarkerFaceAlpha', 0.4);
end
xlim([-20 20]); ylim([-20 30]);
xlabel('H (deg)'); ylabel('V (deg)'); title('Eye target locations');
legend({'Success','Failure'}, 'FontSize', 8);

% 3g: Success rate per rec x task type
subplot(3, 3, [7 8 9]);
hold on;
bar_w = 0.8 / length(tt_names);
x_base = 1:nR;
for ii = 1:length(tt_names)
    rates = zeros(1, nR);
    for ri = 1:nR
        mask = strcmp(D(ri).ttypes, tt_names{ii});
        n = sum(mask);
        ok = sum(D(ri).success(mask));
        if n > 0
            rates(ri) = 100*ok/n ;
        else 
            rates(ri)=NaN;
        end
    end
    offset = (ii - (length(tt_names)+1)/2) * bar_w;
    bar(x_base + offset, rates, bar_w*0.9, 'FaceColor', tt_cols(ii,:), 'FaceAlpha', 0.85);
end
set(gca, 'XTick', 1:nR, 'XTickLabel', cellfun(@(r) ['rec' r], RECS, 'UniformOutput', false));
ylabel('Success rate (%)'); ylim([0 115]);
title('Success rate per rec × task type');
legend(strrep(tt_names, '_', ' '), 'FontSize', 7, 'NumColumns', 2, 'Location', 'northeast');

saveas(fig3, fullfile(OUT_DIR, sprintf('effectors_%s_combined.png', DAY)));
fprintf('Saved: effectors_%s_combined.png\n', DAY);

% ── Print summary table ───────────────────────────────────────────────────────
fprintf('\n%s\n', repmat('=', 1, 65));
fprintf('  EFFECTOR SUMMARY — Bowser %s\n', DAY);
fprintf('%s\n', repmat('=', 1, 65));
fprintf('  %5s  %5s  %5s  %6s  %6s  %7s  %8s  %9s\n', ...
        'Rec','N','Succ','Succ%','SaccN','ReachN','SaccRT','ReachRT');
fprintf('%s\n', repmat('-', 1, 65));
total_n = 0; total_ok = 0;
for ri = 1:nR
    d   = D(ri);
    n   = length(d.trial);
    ok  = sum(d.success);
    srt = d.sacc_start - d.go;
    rrt = d.reach_start - d.go;
    sn  = sum(~isnan(d.sacc_start));
    rn  = sum(~isnan(d.reach_start));
    smed = median(srt(~isnan(srt)), 'omitnan');
    rmed = median(rrt(~isnan(rrt)), 'omitnan');
    fprintf('  %5s  %5d  %5d  %5.0f%%  %6d  %7d  %8.0f  %9.0f\n', ...
            d.rec, n, ok, 100*ok/max(n,1), sn, rn, smed, rmed);
    total_n  = total_n  + n;
    total_ok = total_ok + ok;
end
fprintf('%s\n', repmat('=', 1, 65));
fprintf('  %5s  %5d  %5d  %5.0f%%\n', 'TOTAL', total_n, total_ok, 100*total_ok/max(total_n,1));
fprintf('\nAll figures saved to: %s\n', OUT_DIR);
