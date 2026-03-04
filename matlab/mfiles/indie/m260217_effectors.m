%% m260216_effectors.m

%% Setup
addpath(genpath('/mnt/pesaranlab/matlab/Monkeys'));
Bowser_Behavior_AlexRig;
global MONKEYDIR

day = '260216';
load(fullfile(MONKEYDIR, day, 'mat', 'AllTrials.mat'), 'AllTrials');

%%
% the main effector block had trial types
% simple saccade touch (must look and reach to same location)
% center out reach
% "delayed saccade" which was actually just a single saccade a la simple
% touch
% center out saccade touch

% find blocks of 20 trials that contain all three
all_trial_types = {AllTrials.PyTaskType};

[G, unique_vals] = findgroups(all_trial_types);
counts = splitapply(@numel, all_trial_types, G);


%% find parts of the day where trials were interleaved
group_size = 20;
N = numel(AllTrials);

n_groups = floor(N / group_size);   % ignore leftover entries at end
groups_with_all = false(n_groups,1);

effector_ind = false(1,N);

for g = 1:n_groups
    
    idx_start = (g-1)*group_size + 1;
    idx_end   = g*group_size;
    
    group_vals = all_trial_types(idx_start:idx_end);
    
    % Check if all uniqueVals are present
    groups_with_all(g) = all(ismember(unique_vals, group_vals));
    if groups_with_all(g)==1
        effector_ind(idx_start:idx_end)=true;
    end
    
end
%% refine
effector_trials = AllTrials(effector_ind);
G_effector = G(effector_ind);
N_effector = length(effector_trials);

saccade_trials_remove = false(1,N_effector);
for n = 1:N_effector
    TargetValues=effector_trials(n).TargetValues;
    TargetValues = TargetValues{1};
    if G(n)==2 && (length(TargetValues)>2)
        saccade_trials_remove(n)=true;
    end
end

effector_trials(saccade_trials_remove==1)=[];
G_effector(saccade_trials_remove==1)=[];
N_effector = length(effector_trials);

%%
% target names by trial type
n_types = length(unique_vals);
example_trial = zeros(1,n_types);
for n = 1:n_types
    example_trial(n) = find(G_effector==n,1);
end

TargetValues = [effector_trials(example_trial).TargetValues];

type_targets = {{'left','right'},{'fixation'},...
    {'top','topright','toplift'},{'Fix'}};

target_aggregate = cell(2,n_types);


for n = 1:N_effector
    TargetValues = effector_trials(n).TargetValues;
    TargetValues = TargetValues{1};
% need to figure out which target was actually used in the trial. Target
% numbers have gotten a little messy with different trial types
    n_targets = length(type_targets{n});
    for m = 1:n_targets
        name = {TargetValues(m).name};  
        if strcmp(name,TargetValues{n}{m})
            target_aggregate{1,m}=[target_aggregate{1,m},...
                TargetValues(m).angle];
            target_aggregate{2,m}=[target_aggregate{2,m},...
                success];
        end
    end

end


