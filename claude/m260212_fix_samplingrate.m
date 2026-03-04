% Check and fix sampling rate in all rec*.experiment.mat files for 260212
% Strategy: copy the good prototype over each rec's experiment.mat
day_dir = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260212';
proto_file = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/Bowser_Behavior_AlexRig/prototype.experiment.mat';
rec_dirs = dir(fullfile(day_dir, '0*'));
rec_dirs = rec_dirs([rec_dirs.isdir]);

for i = 1:length(rec_dirs)
    rec_name = rec_dirs(i).name;
    exp_file = fullfile(day_dir, rec_name, sprintf('rec%s.experiment.mat', rec_name));

    % Check current state
    if exist(exp_file, 'file')
        try
            data = load(exp_file);
            fprintf('rec%s BEFORE: samplingrate = %g\n', rec_name, data.experiment.hardware.acquisition.samplingrate);
        catch e
            fprintf('rec%s BEFORE: corrupted or unreadable (%s)\n', rec_name, e.message);
        end
    else
        fprintf('rec%s BEFORE: file missing\n', rec_name);
    end

    % Copy prototype over
    copyfile(proto_file, exp_file);

    % Verify
    data2 = load(exp_file);
    fprintf('rec%s AFTER:  samplingrate = %g\n\n', rec_name, data2.experiment.hardware.acquisition.samplingrate);
end
fprintf('Done.\n');
