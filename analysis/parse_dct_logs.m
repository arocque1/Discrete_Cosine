%% parse_dct_logs.m
% Parses DCT GPU kernel benchmark logs AND serial CPU timing files into a
% single MATLAB table for analysis and plotting.
%
% GPU log files (data/dct_*) contain repeated blocks like:
%
%   #######################Simple Kernel#######################
%   Block size: 8x8
%   Computing for beach_640x480...
%   Setting up the problem...0.006637 s
%   Allocating device variables...0.245211 s
%   Copying data from host to device...0.000119 s
%   Launching simple kernel...0.002091 s
%   Copying data from device to host...0.000653 s
%   Verifying results...TEST PASSED
%
% Serial CPU files (data/*_out.txt) contain just:
%
%   Allocating device variables...0.000015 s
%   Launching algorithm...0.854923 s
%   Freeing memory...0.000069 s
%
% (image name comes from the filename itself, e.g. image1_out.txt -> image1)
% "Launching algorithm" is treated as equivalent to "Launching <x> kernel"
% for GPU runs -- both measure the core compute time.

clear; clc; close all

folder = 'data';
gpuFolder = fullfile(folder, 'gpu');
serialFolder = fullfile(folder, 'serial');

if ~isfolder(gpuFolder)
    error('Folder "%s" not found. Check your MATLAB current directory (pwd: %s) and that the folder exists there.', gpuFolder, pwd);
end
if ~isfolder(serialFolder)
    error('Folder "%s" not found. Check your MATLAB current directory (pwd: %s) and that the folder exists there.', serialFolder, pwd);
end

allRows = {};

%% ---- Parse GPU kernel log files (dct_*) ----

fileList = dir(fullfile(gpuFolder, 'dct_*'));

if isempty(fileList)
    warning('No files matching "dct_*" found in "%s".', gpuFolder);
end

files = cell(numel(fileList), 2);
for i = 1:numel(fileList)
    fname = fileList(i).name;
    files{i,1} = fullfile(gpuFolder, fname);

    % Derive kernel label from filename, e.g. "dct_coarse_a.sh.o123" -> "Coarse A"
    tok = regexp(fname, '^dct_(.+?)[._]sh', 'tokens', 'once');
    if isempty(tok)
        label = fname; % fallback if it doesn't match the expected pattern
    else
        label = strrep(tok{1}, '_', ' ');
        label = regexprep(label, '(^|\s)(\w)', '${upper($2)}'); % capitalize each word
    end
    files{i,2} = label;
end

for f = 1:size(files,1)
    fname = files{f,1};
    label = files{f,2};

    text = fileread(fname);

    % Split into blocks on the banner line (one block per image run)
    blocks = regexp(text, '#+.*?#+', 'split');
    blocks = blocks(2:end); % first split piece is empty/preamble

    for b = 1:numel(blocks)
        blk = blocks{b};

        imgName   = regexp_first(blk, 'Computing for (\S+?)\.\.\.', 1);
        blockSize = regexp_first(blk, 'Block size:\s*(\S+)', 1);
        coarsen   = regexp_first(blk, 'Coarsening:\s*(\d+)', 1);

        setupT  = str2double_or_nan(regexp_first(blk, 'Setting up the problem\.\.\.([\d\.]+) s', 1));
        allocT  = str2double_or_nan(regexp_first(blk, 'Allocating device variables\.\.\.([\d\.]+) s', 1));
        h2dT    = str2double_or_nan(regexp_first(blk, 'Copying data from host to device\.\.\.([\d\.]+) s', 1));
        kernelT = str2double_or_nan(regexp_first(blk, 'Launching \S+ kernel\.\.\.([\d\.]+) s', 1));
        d2hT    = str2double_or_nan(regexp_first(blk, 'Copying data from device to host\.\.\.([\d\.]+) s', 1));

        passed = ~isempty(regexp(blk, 'TEST PASSED', 'once'));
        failed = ~isempty(regexp(blk, 'TEST FAILED', 'once'));

        if isempty(imgName)
            continue; % skip empty trailing block
        end

        totalT = sum([setupT allocT h2dT kernelT d2hT], 'omitnan');

        if isempty(coarsen)
            coarsenVal = NaN;
        else
            coarsenVal = str2double(coarsen);
        end

        allRows(end+1,:) = { label, imgName, blockSize, coarsenVal, ...
            setupT, allocT, h2dT, kernelT, d2hT, totalT, passed }; %#ok<SAGROW>
    end
end

%% ---- Parse serial CPU timing files (*_out.txt) ----

serialFileList = dir(fullfile(serialFolder, '*_out.txt'));

if isempty(serialFileList)
    warning('No files matching "*_out.txt" found in "%s".', serialFolder);
end

for i = 1:numel(serialFileList)
    fname = serialFileList(i).name;
    fpath = fullfile(serialFolder, fname);

    imgName = regexprep(fname, '_out\.txt$', '');

    text = fileread(fpath);

    allocT  = str2double_or_nan(regexp_first(text, 'Allocating device variables\.\.\.([\d\.]+) s', 1));
    kernelT = str2double_or_nan(regexp_first(text, 'Launching algorithm\.\.\.([\d\.]+) s', 1));
    freeT   = str2double_or_nan(regexp_first(text, 'Freeing memory\.\.\.([\d\.]+) s', 1));

    if isempty(imgName) || (isnan(allocT) && isnan(kernelT) && isnan(freeT))
        continue; % skip anything that didn't actually match the expected format
    end

    totalT = sum([allocT kernelT freeT], 'omitnan');

    % Serial has no setup/H2D/D2H phases and no pass/fail verification step --
    % mark Passed = true so it's never excluded by the "exclude failed" filter below.
    allRows(end+1,:) = { 'Serial', imgName, '', NaN, ...
        NaN, allocT, NaN, kernelT, NaN, totalT, true }; %#ok<SAGROW>
end

%% ---- Build table ----

if isempty(allRows)
    error('No data parsed from any file. Check that your log files match the expected format.');
end

T = cell2table(allRows, 'VariableNames', ...
    {'Kernel','Image','BlockSize','Coarsening', ...
     'SetupTime','AllocTime','H2DTime','KernelTime','D2HTime','TotalTime','Passed'});

disp(T);

% Flag any failed verifications so they don't silently pollute plots
failedRows = T(~T.Passed, :);
if ~isempty(failedRows)
    fprintf('\nWARNING: %d run(s) failed verification:\n', height(failedRows));
    disp(failedRows(:, {'Kernel','Image','BlockSize','Coarsening','Passed'}));
end

save('dct_timing_results.mat', 'T'); % saves the FULL table, including failures, for reference

% ---- Exclude failed runs from everything plotted below ----
T = T(T.Passed, :);

%% ---- Serial-only plot: kernel time by image ----

Tserial = T(strcmp(T.Kernel, 'Serial'), :);
if ~isempty(Tserial)
    serialImages = unique(Tserial.Image, 'stable');
    serialImages = sort_by_area(serialImages);

    serialData = nan(numel(serialImages), 1);
    for i = 1:numel(serialImages)
        mask = strcmp(Tserial.Image, serialImages{i});
        if any(mask)
            serialData(i) = Tserial.KernelTime(find(mask,1));
        end
    end

    figure;
    bar(serialData);
    set(gca, 'XTickLabel', serialImages, 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    ylabel('Kernel Time (s)');
    title('Serial (CPU) Kernel Time by Image');
    grid on;
end

%% ---- Millisecond-converted copy for all GPU kernel plots below ----
% (Serial-only plot above stays in seconds; everything else uses ms.)

%T = T;
%T.KernelTime = T.KernelTime * 1000;

%% ---- Determine best-performing setting overall (across all images) per GPU method ----

Tgpu = T(~strcmp(T.Kernel, 'Serial'), :);

bestKernels = unique(Tgpu.Kernel, 'stable');
chosenSetting = cell(numel(bestKernels), 1);      % display label, e.g. "16x16" or "8x8, C=2"
chosenBlockSize = cell(numel(bestKernels), 1);    % stored separately for mask matching
chosenCoarsen = nan(numel(bestKernels), 1);       % stored separately for mask matching

for k = 1:numel(bestKernels)
    kname = bestKernels{k};
    Tk = Tgpu(strcmp(Tgpu.Kernel, kname), :);

    if startsWith(kname, 'Shared')
        settingVals = unique(Tk.BlockSize, 'stable');
        avgTimes = nan(numel(settingVals),1);
        for s = 1:numel(settingVals)
            avgTimes(s) = mean(Tk.KernelTime(strcmp(Tk.BlockSize, settingVals{s})), 'omitnan');
        end
        [~, bestIdx] = min(avgTimes);
        chosenBlockSize{k} = settingVals{bestIdx};
        chosenSetting{k} = settingVals{bestIdx};

    elseif startsWith(kname, 'Coarse')
        % Pick the best joint (BlockSize, Coarsening) combination
        combos = unique(Tk(:, {'BlockSize','Coarsening'}));
        avgTimes = nan(height(combos),1);
        for s = 1:height(combos)
            mask = strcmp(Tk.BlockSize, combos.BlockSize{s}) & (Tk.Coarsening == combos.Coarsening(s));
            avgTimes(s) = mean(Tk.KernelTime(mask), 'omitnan');
        end
        [~, bestIdx] = min(avgTimes);
        chosenBlockSize{k} = combos.BlockSize{bestIdx};
        chosenCoarsen(k) = combos.Coarsening(bestIdx);
        chosenSetting{k} = sprintf('%s, C=%d', combos.BlockSize{bestIdx}, combos.Coarsening(bestIdx));

    else
        chosenSetting{k} = ''; % e.g. Simple has no tunable setting
    end
end

fprintf('\nBest overall setting chosen per method:\n');
for k = 1:numel(bestKernels)
    if isempty(chosenSetting{k})
        fprintf('  %-12s : (no tunable setting)\n', bestKernels{k});
    else
        fprintf('  %-12s : %s\n', bestKernels{k}, chosenSetting{k});
    end
end

%% ---- Build Tmain: all Serial rows + each GPU method's best-setting rows only ----

kernels = unique(T.Kernel, 'stable');
Tmain = T([], :); % empty table with same variable structure

for k = 1:numel(kernels)
    kname = kernels{k};
    if strcmp(kname, 'Serial')
        mask = strcmp(T.Kernel, kname);
    else
        mask = best_setting_mask(T, kname, bestKernels, chosenBlockSize, chosenCoarsen);
    end
    Tmain = [Tmain; T(mask, :)]; %#ok<AGROW>
end

% Legend labels showing each method's chosen setting, e.g. "Shared (16x16)"
legendLabels = cell(numel(kernels), 1);
for k = 1:numel(kernels)
    kname = kernels{k};
    if strcmp(kname, 'Serial')
        legendLabels{k} = 'Serial';
        continue;
    end
    bIdx = find(strcmp(bestKernels, kname), 1);
    if isempty(bIdx) || isempty(chosenSetting{bIdx})
        legendLabels{k} = kname;
    else
        legendLabels{k} = sprintf('%s (%s)', kname, chosenSetting{bIdx});
    end
end

%% ---- Main plot: all images, each method at its best overall setting (+ Serial) ----

images = unique(Tmain.Image, 'stable');
images = sort_by_area(images);

plotData = nan(numel(images), numel(kernels));
for i = 1:numel(images)
    for k = 1:numel(kernels)
        mask = strcmp(Tmain.Image, images{i}) & strcmp(Tmain.Kernel, kernels{k});
        if any(mask)
            plotData(i,k) = Tmain.KernelTime(find(mask,1));
        end
    end
end

figure;
bar(plotData);
set(gca, 'XTickLabel', images, 'XTickLabelRotation', 45);
set(gca, 'TickLabelInterpreter', 'none');
legend(legendLabels, 'Location', 'northwest');
ylabel('Kernel Time (s)');
title('GPU/CPU Kernel Time by Image and Kernel Variant (each method at its best setting)');
grid on;

%% ---- Split into sub-plots: test images, small (640x...) images, large images ----

isTest  = startsWith(images, 'test');
isSmall = contains(images, '640x') | strcmp(images, 'image1');
isLarge = ~isTest & ~isSmall;

categories = {
    isTest,  'Test Images',  'test_images';
    isSmall, 'Small Images', 'small_images';
    isLarge, 'Large Images', 'large_images';
};

for c = 1:size(categories,1)
    mask = categories{c,1};
    if ~any(mask)
        continue;
    end

    figure;
    bar(plotData(mask,:));
    set(gca, 'XTickLabel', images(mask), 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(legendLabels, 'Location', 'northwest');
    ylabel('Kernel Time (s)');
    title(['GPU/CPU Kernel Time - ' categories{c,2} ' (each method at its best setting)']);
    grid on;
end

%% ---- Shared kernel plot: one bar per tile size (full sweep, not "best setting") ----

Tshared = T(strcmp(T.Kernel, 'Shared'), :);
if ~isempty(Tshared)
    sharedImages = unique(Tshared.Image, 'stable');
    sharedImages = sort_by_area(sharedImages);
    tileSizes = unique(Tshared.BlockSize, 'stable');

    sharedData = nan(numel(sharedImages), numel(tileSizes));
    for i = 1:numel(sharedImages)
        for s = 1:numel(tileSizes)
            mask = strcmp(Tshared.Image, sharedImages{i}) & strcmp(Tshared.BlockSize, tileSizes{s});
            if any(mask)
                sharedData(i,s) = Tshared.KernelTime(find(mask,1));
            end
        end
    end

    figure;
    bar(sharedData);
    set(gca, 'XTickLabel', sharedImages, 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(tileSizes, 'Location', 'northwest');
    ylabel('Kernel Time (s)');
    title('Shared Kernel - Kernel Time by Tile Size');
    grid on;
end

%% ---- Coarsening plot: one bar per coarsening factor, for Coarse A and Coarse B (full sweep) ----

Tcoarse = T(startsWith(T.Kernel, 'Coarse'), :);
if ~isempty(Tcoarse)
    coarseSeriesLabel = cell(height(Tcoarse), 1);
    for i = 1:height(Tcoarse)
        coarseSeriesLabel{i} = sprintf('%s (C=%d)', Tcoarse.Kernel{i}, Tcoarse.Coarsening(i));
    end
    Tcoarse.SeriesLabel = coarseSeriesLabel;

    coarseImages = unique(Tcoarse.Image, 'stable');
    coarseImages = sort_by_area(coarseImages);
    coarseSeries = unique(Tcoarse.SeriesLabel, 'stable');

    coarseData = nan(numel(coarseImages), numel(coarseSeries));
    for i = 1:numel(coarseImages)
        for s = 1:numel(coarseSeries)
            mask = strcmp(Tcoarse.Image, coarseImages{i}) & strcmp(Tcoarse.SeriesLabel, coarseSeries{s});
            if any(mask)
                coarseData(i,s) = Tcoarse.KernelTime(find(mask,1));
            end
        end
    end

    figure;
    bar(coarseData);
    set(gca, 'XTickLabel', coarseImages, 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(coarseSeries, 'Location', 'northwest');
    ylabel('Kernel Time (s)');
    title('Coarsening Kernels - Kernel Time by Coarsening Factor (block size=8x8)');
    grid on;
end

%% ==========================================================================
%% GPU-ONLY PLOTS (same breakdown as above, excluding Serial entirely)
%% ==========================================================================

TmainGpu = Tmain(~strcmp(Tmain.Kernel, 'Serial'), :);

kernelsGpu = unique(TmainGpu.Kernel, 'stable');
legendLabelsGpu = legendLabels(~strcmp(kernels, 'Serial'));

imagesGpu = unique(TmainGpu.Image, 'stable');
imagesGpu = sort_by_area(imagesGpu);

plotDataGpu = nan(numel(imagesGpu), numel(kernelsGpu));
for i = 1:numel(imagesGpu)
    for k = 1:numel(kernelsGpu)
        mask = strcmp(TmainGpu.Image, imagesGpu{i}) & strcmp(TmainGpu.Kernel, kernelsGpu{k});
        if any(mask)
            plotDataGpu(i,k) = TmainGpu.KernelTime(find(mask,1));
        end
    end
end

figure;
bar(plotDataGpu);
set(gca, 'XTickLabel', imagesGpu, 'XTickLabelRotation', 45);
set(gca, 'TickLabelInterpreter', 'none');
legend(legendLabelsGpu, 'Location', 'northwest');
ylabel('Kernel Time (s)');
title('GPU Kernel Time by Image and Kernel Variant (each method at its best setting)');
grid on;

%% ---- Split into sub-plots: test images, small (640x...) images, large images (GPU only) ----

isTestGpu  = startsWith(imagesGpu, 'test');
isSmallGpu = contains(imagesGpu, '640x') | strcmp(imagesGpu, 'image1');
isLargeGpu = ~isTestGpu & ~isSmallGpu;

categoriesGpu = {
    isTestGpu,  'Test Images',  'test_images';
    isSmallGpu, 'Small Images', 'small_images';
    isLargeGpu, 'Large Images', 'large_images';
};

for c = 1:size(categoriesGpu,1)
    mask = categoriesGpu{c,1};
    if ~any(mask)
        continue;
    end

    figure;
    bar(plotDataGpu(mask,:));
    set(gca, 'XTickLabel', imagesGpu(mask), 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(legendLabelsGpu, 'Location', 'northwest');
    ylabel('Kernel Time (s)');
    title(['GPU Kernel Time - ' categoriesGpu{c,2} ' (each method at its best setting)']);
    ax = gca;
    ax.YAxis.Exponent = 0;
    grid on;
end

%% ---- Shared kernel plot: one bar per tile size (GPU only, full sweep -- Shared is always GPU) ----

TsharedGpu = Tgpu(strcmp(Tgpu.Kernel, 'Shared'), :);
if ~isempty(TsharedGpu)
    sharedImagesGpu = unique(TsharedGpu.Image, 'stable');
    sharedImagesGpu = sort_by_area(sharedImagesGpu);
    tileSizesGpu = unique(TsharedGpu.BlockSize, 'stable');

    sharedDataGpu = nan(numel(sharedImagesGpu), numel(tileSizesGpu));
    for i = 1:numel(sharedImagesGpu)
        for s = 1:numel(tileSizesGpu)
            mask = strcmp(TsharedGpu.Image, sharedImagesGpu{i}) & strcmp(TsharedGpu.BlockSize, tileSizesGpu{s});
            if any(mask)
                sharedDataGpu(i,s) = TsharedGpu.KernelTime(find(mask,1));
            end
        end
    end

    figure;
    bar(sharedDataGpu);
    set(gca, 'XTickLabel', sharedImagesGpu, 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(tileSizesGpu, 'Location', 'northwest');
    ylabel('Kernel Time (s)');
    title('Shared Kernel - Kernel Time by Tile Size');
    grid on;
end

%% ---- Coarsening plot: one bar per coarsening factor (GPU only, full sweep -- Coarse is always GPU) ----

TcoarseGpu = Tgpu(startsWith(Tgpu.Kernel, 'Coarse'), :);
if ~isempty(TcoarseGpu)
    coarseSeriesLabelGpu = cell(height(TcoarseGpu), 1);
    for i = 1:height(TcoarseGpu)
        coarseSeriesLabelGpu{i} = sprintf('%s (C=%d)', TcoarseGpu.Kernel{i}, TcoarseGpu.Coarsening(i));
    end
    TcoarseGpu.SeriesLabel = coarseSeriesLabelGpu;

    coarseImagesGpu = unique(TcoarseGpu.Image, 'stable');
    coarseImagesGpu = sort_by_area(coarseImagesGpu);
    coarseSeriesGpu = unique(TcoarseGpu.SeriesLabel, 'stable');

    coarseDataGpu = nan(numel(coarseImagesGpu), numel(coarseSeriesGpu));
    for i = 1:numel(coarseImagesGpu)
        for s = 1:numel(coarseSeriesGpu)
            mask = strcmp(TcoarseGpu.Image, coarseImagesGpu{i}) & strcmp(TcoarseGpu.SeriesLabel, coarseSeriesGpu{s});
            if any(mask)
                coarseDataGpu(i,s) = TcoarseGpu.KernelTime(find(mask,1));
            end
        end
    end

    figure;
    bar(coarseDataGpu);
    set(gca, 'XTickLabel', coarseImagesGpu, 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(coarseSeriesGpu, 'Location', 'northwest');
    ylabel('Kernel Time (s)');
    title('Coarsening Kernels - Kernel Time by Coarsening Factor');
    grid on;
end
%% ==========================================================================
%% TOTAL PROGRAM TIME PLOTS (Setup+Alloc+H2D+Kernel+D2H), best setting, GPU only
%% ==========================================================================
% Reuses the best-setting choices already determined above (chosenBlockSize,
% chosenCoarsen) but compares TotalTime instead of KernelTime, and excludes
% Serial entirely.

TmainGpuTotal = Tgpu([], :);
for k = 1:numel(bestKernels)
    kname = bestKernels{k};
    mask = best_setting_mask(Tgpu, kname, bestKernels, chosenBlockSize, chosenCoarsen);
    TmainGpuTotal = [TmainGpuTotal; Tgpu(mask, :)]; %#ok<AGROW>
end

imagesGpuTotal = unique(TmainGpuTotal.Image, 'stable');
imagesGpuTotal = sort_by_area(imagesGpuTotal);

plotDataGpuTotal = nan(numel(imagesGpuTotal), numel(bestKernels));
for i = 1:numel(imagesGpuTotal)
    for k = 1:numel(bestKernels)
        mask = strcmp(TmainGpuTotal.Image, imagesGpuTotal{i}) & strcmp(TmainGpuTotal.Kernel, bestKernels{k});
        if any(mask)
            plotDataGpuTotal(i,k) = TmainGpuTotal.TotalTime(find(mask,1));
        end
    end
end

legendLabelsGpuTotal = cell(numel(bestKernels), 1);
for k = 1:numel(bestKernels)
    if isempty(chosenSetting{k})
        legendLabelsGpuTotal{k} = bestKernels{k};
    else
        legendLabelsGpuTotal{k} = sprintf('%s (%s)', bestKernels{k}, chosenSetting{k});
    end
end

figure;
bar(plotDataGpuTotal);
set(gca, 'XTickLabel', imagesGpuTotal, 'XTickLabelRotation', 45);
set(gca, 'TickLabelInterpreter', 'none');
legend(legendLabelsGpuTotal, 'Location', 'northwest');
ylabel('Total Program Time (s)');
title('Total Program Time by Image and Kernel Variant (each method at its best setting)');
ax = gca;
ax.YAxis.Exponent = 0;
grid on;

%% ---- Split into sub-plots: test images, small (640x...) images, large images (Total Time, GPU only) ----

isTestGpuTotal  = startsWith(imagesGpuTotal, 'test');
isSmallGpuTotal = contains(imagesGpuTotal, '640x') | strcmp(imagesGpuTotal, 'image1');
isLargeGpuTotal = ~isTestGpuTotal & ~isSmallGpuTotal;

categoriesGpuTotal = {
    isTestGpuTotal,  'Test Images',  'test_images';
    isSmallGpuTotal, 'Small Images', 'small_images';
    isLargeGpuTotal, 'Large Images', 'large_images';
};

for c = 1:size(categoriesGpuTotal,1)
    mask = categoriesGpuTotal{c,1};
    if ~any(mask)
        continue;
    end

    figure;
    bar(plotDataGpuTotal(mask,:));
    set(gca, 'XTickLabel', imagesGpuTotal(mask), 'XTickLabelRotation', 45);
    set(gca, 'TickLabelInterpreter', 'none');
    legend(legendLabelsGpuTotal, 'Location', 'northwest');
    ylabel('Total Program Time (s)');
    title(['Total Program Time - ' categoriesGpuTotal{c,2} ' (each method at its best setting)']);
    ax = gca;
    ax.YAxis.Exponent = 0;
    grid on;
end

%% ---- Helper functions ----
function mask = best_setting_mask(Tbl, kname, bestKernels, chosenBlockSize, chosenCoarsen)
    mask = strcmp(Tbl.Kernel, kname);
    kIdx = find(strcmp(bestKernels, kname), 1);
    if isempty(kIdx)
        return;
    end
    if startsWith(kname, 'Shared')
        mask = mask & strcmp(Tbl.BlockSize, chosenBlockSize{kIdx});
    elseif startsWith(kname, 'Coarse')
        mask = mask & strcmp(Tbl.BlockSize, chosenBlockSize{kIdx}) & (Tbl.Coarsening == chosenCoarsen(kIdx));
    end
end

function sortedNames = sort_by_area(names)
    areas = cellfun(@get_image_area, names);
    [~, sortIdx] = sort(areas);
    sortedNames = names(sortIdx);
end

function area = get_image_area(name)
    tok = regexp(name, '(\d+)x(\d+)', 'tokens', 'once');
    if isempty(tok)
        area = 0; % unrecognized name pattern sorts first
    else
        area = str2double(tok{1}) * str2double(tok{2});
    end
end

function val = regexp_first(str, pattern, groupIdx)
    tok = regexp(str, pattern, 'tokens', 'once');
    if isempty(tok)
        val = '';
    else
        val = tok{groupIdx};
    end
end

function val = str2double_or_nan(str)
    if isempty(str)
        val = NaN;
    else
        val = str2double(str);
    end
end