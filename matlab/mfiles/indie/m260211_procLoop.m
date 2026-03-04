

% m260211_procLoop.m - Processing loop for Bowser_Behavior_AlexRig
% Modeled after m250702_procLoop_afterRos_thalamus.m
% Adapted for AlexRig data (procThalamus_indie.py output)

%% Setup
addpath(genpath('/mnt/pesaranlab/matlab/Monkeys'));
Bowser_Behavior_AlexRig;  % sets MONKEYDIR, adds paths

global MONKEYDIR

current_dir = pwd;

% Use local directories until MONKEYDIR permissions are fixed
addpath(genpath('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude'))
local_dir = MONKEYDIR;
excel_dir = fullfile(local_dir, 'excel');
fig_dir_base = fullfile(local_dir, 'matlab', 'figures');

% AlexRig day directories start with '26'
% Specify which days to process (comment out to process all)
% target_days = {'260212', '260213', '260216', '260217', '260218', ...
%    '260219', '260220', '260224', '260225', '260226', '260302'};
target_days = {'260220'};
dirs = dir(fullfile(MONKEYDIR, '26*'));
dirs = dirs([dirs.isdir]);
days = {dirs.name};
if exist('target_days', 'var') && ~isempty(target_days)
    days = intersect(days, target_days);
end

valid_file = fullfile(excel_dir, 'valid_recordings.xlsx');

for d = 1:length(days)
    try
        day = days{d};
        daydir = dir(fullfile(MONKEYDIR, day));
        daydir = daydir([daydir.isdir]);
        subdirs = {daydir.name};
        % 
        if ismember('001', subdirs) 
            fprintf('\n=== Processing day %s ===\n', day);

            % Ensure valid_recordings.xlsx exists
            if ~exist(valid_file, 'file')
                valid = table({}, {}, 'VariableNames', {'Day', 'Rec'});
                writetable(valid, valid_file);
            end
            valid = readtable(valid_file);

            recs = valid.Rec(strcmp(valid.Day, day));
            if isempty(recs)
                % Simplified add_all_recs_to_valid for behavior-only rig
                add_all_recs_to_valid_alexrig(day, valid_file);
                valid = readtable(valid_file);
                recs = valid.Rec(strcmp(valid.Day, day));
            end

            fprintf('  Recs to process: %s\n', strjoin(recs, ', '));

            %% procEvents (per-rec with try/catch)
            cd /vol/brains/raid/analyze/proc/PyTaskCtrl/v7
            % 
            % for iR = 1:length(recs)
        %     %     try
        %     %         procEvents_patched(day, recs{iR});
        %     %     catch e
        %     %         fprintf('  procEvents error on rec %s: %s\n', recs{iR}, e.message);
        %     %         if ~isempty(e.stack)
        %     %             fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
        %     %         end
        %     %     end
        %     % end
        %     % 
            for iR = 1:length(recs)
                try
                    % Alex rig has issues with display sensor. first get
                    % task events so we can look at the display in relevant
                    % time periods
                    procEvents_noDisplay(day, recs{iR});
                catch e
                    fprintf('  procEvents error on rec %s: %s\n', recs{iR}, e.message);
                    if ~isempty(e.stack)
                        fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
                    end
                end
            end

            m260216_detect_display_states(day); % claude code that will save corrected
            close all
            %display signal

            for iR = 1:length(recs)
                try
                    procEvents(day, recs{iR});
                catch e
                    fprintf('  procEvents error on rec %s: %s\n', recs{iR}, e.message);
                end
            end

            %% procEye
            for iR = 1:length(recs)
                try
                    procEye(day, recs{iR});
                catch e
                    fprintf('  procEye error on rec %s: %s\n', recs{iR}, e.message);
                    if ~isempty(e.stack)
                        fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
                    end
                end
            end

            %% procSaccade
            for iR = 1:length(recs)
                try
                    procSaccade(day, recs{iR});
                catch e
                    fprintf('  procSaccade error on rec %s: %s\n', recs{iR}, e.message);
                    if ~isempty(e.stack)
                        fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
                    end
                end
            end

            %% procHand 
            for iR = 1:length(recs)
                try
                    procHand(day, recs{iR});
                catch e
                    fprintf('  procHand error on rec %s: %s\n', recs{iR}, e.message);
                    if ~isempty(e.stack)
                        fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
                    end
                end
            end

            %% procReach 
            for iR = 1:length(recs)
                try
                    procReach(day, recs{iR});
                catch e
                    fprintf('  procReach error on rec %s: %s\n', recs{iR}, e.message);
                    if ~isempty(e.stack)
                        fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
                    end
                end
            end

            %% saveTrials
            try

                saveTrials(day); % skipped for now
                saveAllTrials(day); % skipped for now
            catch e
                fprintf('  saveTrials error: %s\n', e.message);
                if ~isempty(e.stack)
                    fprintf('    in %s (line %d): %s\n', e.stack(1).name, e.stack(1).line, e.stack(1).file);
                end
            end

            fprintf('=== Done day %s ===\n', day);
        end
   catch e
       fprintf('Error on day %s: %s\n', days{d}, e.message);
   end
end

cd(current_dir);


%% ========================================================================
function add_all_recs_to_valid_alexrig(day, excel_file)
% Simplified version of add_all_recs_to_valid for behavior-only AlexRig.
% No electrophysiology dependencies (no probes, towers, etc.)
    global MONKEYDIR

    valid = readtable(excel_file);

    day_path = fullfile(MONKEYDIR, day);
    contents = dir(day_path);
    dir_flags = [contents.isdir];
    sub_folders = contents(dir_flags);

    for n = 1:length(sub_folders)
        folder = sub_folders(n).name;
        if ~isempty(regexp(folder, '^0\d\d$', 'once'))
            % Check if already in table
            already_exists = any(strcmp(valid.Day, day) & strcmp(valid.Rec, folder));
            if ~already_exists
                new_row = table({day}, {folder}, 'VariableNames', {'Day', 'Rec'});
                valid = [valid; new_row];
            end
        end
    end

    writetable(valid, excel_file);
    fprintf('  Added %s recs to valid_recordings.xlsx\n', day);
end
