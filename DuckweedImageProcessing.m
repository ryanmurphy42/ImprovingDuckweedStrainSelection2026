% Photo Analysis Code Version 3

% Reproducible random number generation
rng(1,'twister');

% --------------------------------------------------------------
% BATCH IMAGE INPUT & USER SETTINGS
% --------------------------------------------------------------
imageDir = 'Ex5Photos';

dayFolders = dir(imageDir);
dayFolders = dayFolders([dayFolders.isdir]);          % keep folders only
dayFolders = dayFolders(~ismember({dayFolders.name}, ...
                     {'.','..'}));                     % remove . and ..

numDishes = 6;                       % fixed 3×2 layout
rimRange  = [390 410];               % pixel radius range

pxPerMm      = 21.15;           % ruler calibration (pixels per mm)
mm_per_pixel = 1 / pxPerMm;
px2mm2       = mm_per_pixel^2;  % same for every dish and image

% --------------------------------------------------------------
% RESULTS STORAGE (ONE ROW PER DISH)
% --------------------------------------------------------------
results = table( ...
    strings(0,1), ...   % DishID
    zeros(0,1), ...     % ImageIndex
    zeros(0,1), ...     % DishIndex
    zeros(0,1), ...     % Day
    zeros(0,1), ...     % DuckweedArea_all_mm2
    zeros(0,1), ...     % DuckweedArea_NoRemoval_mm2
    zeros(0,1), ...     % DuckweedArea_HSVOnly_mm2
    zeros(0,1), ...     % DuckweedArea_GrayDual_mm2
    zeros(0,1), ...     % DuckweedArea_GrayUniform_mm2
    zeros(0,1), ...     % ProblematicArea_mm2
    'VariableNames', { ...
        'DishID', ...
        'ImageIndex', ...
        'DishIndex', ...
        'Day', ...
        'DuckweedArea_all_mm2', ...
        'DuckweedArea_NoRemoval_mm2', ...
        'DuckweedArea_HSVOnly_mm2', ...
        'DuckweedArea_GrayDual_mm2', ...
        'DuckweedArea_GrayUniform_mm2', ...
        'ProblematicArea_mm2' ...
    } ...
);

% --------------------------------------------------------------
% MAIN IMAGE LOOP
% --------------------------------------------------------------

for d = 1:numel(dayFolders)

    dayName = dayFolders(d).name;        % e.g. 'Day4'
    dayValue = sscanf(dayName,'Day%d');  % numeric day = 4

    dayPath = fullfile(imageDir, dayName);
    imageFiles = dir(fullfile(dayPath, '*.JPG'));
    numImages = numel(imageFiles);

    if numImages == 0
        warning('No JPG images in %s', dayName);
        continue
    end

for iImg = 1:numImages

    % Load current image
        imagePath = fullfile(dayPath, imageFiles(iImg).name);
        I = imread(imagePath);

        fprintf('Processing %s | image %d / %d: %s\n', ...
            dayName, iImg, numImages, imageFiles(iImg).name);

% --------------------------------------------------------------
%PREPROCESS IMAGE
% --------------------------------------------------------------
Igray = rgb2gray(I);
Igray = im2double(Igray);

Iblur = imgaussfilt(Igray, 2);
Iedge = imsharpen(Iblur,'Radius',2,'Amount',1.5);
Ipre  = mat2gray(imadjust(Iedge));

% --------------------------------------------------------------
% DETECT OUTER RIM CANDIDATES
% --------------------------------------------------------------
[candCenters, candRadii] = imfindcircles( ...
    Ipre, rimRange, ...
    'ObjectPolarity','bright', ...
    'Sensitivity',0.95, ...
    'EdgeThreshold',0.05);

if size(candCenters,1) < numDishes
    error('Only %d circles detected; expected %d.', ...
        size(candCenters,1), numDishes);
end

% --------------------------------------------------------------
% CLUSTER INTO 6 DISHES
% --------------------------------------------------------------
[idx, clusterCenters] = kmeans( ...
    candCenters, numDishes, 'Replicates',5);

outerCenters = zeros(numDishes,2);
outerRadii   = zeros(numDishes,1);

for k = 1:numDishes
    pts = candCenters(idx==k,:);
    rad = candRadii(idx==k);

    d = vecnorm(pts - clusterCenters(k,:),2,2);
    [~, best] = min(d);

    outerCenters(k,:) = pts(best,:);
    outerRadii(k)     = rad(best);
end

% --------------------------------------------------------------
% SPATIAL ORDERING (TOP-LEFT → BOTTOM-RIGHT)
% --------------------------------------------------------------
data = [outerCenters outerRadii];

[~, idxY] = sort(data(:,2));     % top → bottom
data = data(idxY,:);

rowsIdx = reshape(1:6,2,3)';

sortedCenters = zeros(6,2);
sortedRadii   = zeros(6,1);

for r = 1:3
    inds = rowsIdx(r,:);
    rowData = data(inds,:);   % <-- renamed, no collision

    [~, idxX] = sort(rowData(:,1));  % left → right
    rowData = rowData(idxX,:);

    sortedCenters(inds,:) = rowData(:,1:2);
    sortedRadii(inds)     = rowData(:,3);
end

% Overwrite originals
centers      = sortedCenters;
radii        = sortedRadii;


% ---- VISUALIZE ----
%figure; imshow(I); hold on;
%viscircles(centers, radii, 'EdgeColor','g');
%for k = 1:6
%    text(centers(k,1), centers(k,2), sprintf('%d',k), ...
%        'Color','yellow','FontSize',14,'FontWeight','bold');
%end
%plot(outerCenters(:,1), outerCenters(:,2), 'r+', 'MarkerSize', 2, 'LineWidth', 2);
%title('Final Guided Petri Dish Detection');
 
%duckweedArea = zeros(numDishes,1);
%duckweedArea_NoRemoval = zeros(numDishes,1);
%grayArea_Dual = zeros(numDishes,1);
%grayArea_Single = zeros(numDishes,1);
%problematicArea = zeros(numDishes,1);


% --------------------------------------------------------------
% 4. LOOP THROUGH EACH PETRI DISH
% --------------------------------------------------------------

% Create global duckweed mask
BW_total = false(size(I,1), size(I,2));
BW_problematic_total = false(size(I,1), size(I,2));
BW_combined = false(size(I,1), size(I,2));
% Create global removed pixels mask
BW_reject_total = false(size(I,1), size(I,2));  % removed filaments/background

duckweedArea = zeros(numDishes,1);
duckweedArea_NoRemoval = zeros(numDishes,1);
duckweedArea_HSVOnly = zeros(numDishes,1);
grayArea_Dual = zeros(numDishes,1);
grayArea_Single = zeros(numDishes,1);
problematicArea = zeros(numDishes,1);


for k = 1:numDishes
    
    % ----------------------------------------------------------
    % 4A. CREATE A CIRCULAR MASK FOR THIS DISH
    %     - We isolate only the pixels inside the dish circle
    % ----------------------------------------------------------
    [nrows, ncols, ~] = size(I);
    [xx, yy] = meshgrid(1:ncols, 1:nrows);
    
    % Build logical mask: 1 = inside dish, 0 = outside
    mask = (xx - centers(k,1)).^2 + (yy - centers(k,2)).^2 <= radii(k)^2;
    
    % Define inner 40% circle
    innerRadius = round(radii(k) * 0.40);  
    innerCircleMask = (xx - centers(k,1)).^2 + (yy - centers(k,2)).^2 <= innerRadius^2;
    
    % ----------------------------------------------------------
    % 4B. EXTRACT THE DISH IN RGB FORM
    %     - We zero out all pixels outside the dish
    % ----------------------------------------------------------
    dishRGB = I;                  % Start with original RGB
    dishRGB(repmat(~mask,[1 1 3])) = 0; % Apply the circular mask
    
    
    % ----------------------------------------------------------
    % 4C. CONVERT DISH TO HSV FOR COLOUR-BASED SEGMENTATION
    % ----------------------------------------------------------
    dishHSV = rgb2hsv(dishRGB);
    
    H = dishHSV(:,:,1);   % Hue channel (colour — MOST important)
    S = dishHSV(:,:,2);   % Saturation (how "colourful" a pixel is)
    V = dishHSV(:,:,3);   % Value (brightness — less important)
    
    
    % ----------------------------------------------------------
    % 4D. THRESHOLD THE DUCKWEED WITH HSV
    % ----------------------------------------------------------
    % Definition of duckweed:
    duckweedMask_raw = ...
        ((H >= 0.27 & H <= 0.52 & S >= 0.2) | ...
         (H > 0.52 & H <= 0.63 & S >= 0.20 & S <= 1 & V < 0.9706)) ... 
        & mask;
    % Definition of problematic duckweed
    problematicMask = ...
    ((H < 0.27) | ...
     (H < 0.52 & S < 0.20) | ...
     (H >= 0.52 & H < 0.63 & S < 0.20 & V < 0.85)) ... 
     & mask;


    % Final duckweed mask
    BW = duckweedMask_raw;

    pxCount_initial = sum(BW(:));

    seRadius = max(1, round(radii(k) * 0.01));

    duckweedArea_initial = pxCount_initial * px2mm2;

    % ----------------------------------------------------------
    % Grayscale methods
    % ----------------------------------------------------------

    % Dual Method
    BW_gray_inner = (Igray < 0.85) & innerCircleMask;
    BW_gray_outer = (Igray < 0.75) & (mask & ~innerCircleMask);

    BW_gray_dual = BW_gray_inner | BW_gray_outer;

    % Optional light cleanup
    BW_gray_dual = imopen(BW_gray_dual, strel('disk', seRadius));

    pxCount_gray_dual = sum(BW_gray_dual(:));
    grayArea_Dual(k) = (pxCount_gray_dual * px2mm2);
    grayArea_Dual(k) = max(0, grayArea_Dual(k) - 1.3961);
    % -1.3961 for error, 20th percentile

    % Single method
    % Uniform grayscale threshold
    BW_gray_uniform = (Igray < 0.75) & mask;

    % Optional cleanup
    BW_gray_uniform = imopen(BW_gray_uniform, strel('disk', seRadius));

    pxCount_gray_uniform = sum(BW_gray_uniform(:));
    grayArea_Single(k) = (pxCount_gray_uniform * px2mm2);
    grayArea_Single(k) = max(0, grayArea_Single(k) - 1.3961);
    % -1.3961 for error, 20th percentile


    % ----------------------------------------------------------
    % 4E. CLEAN THE MASK (Remove Fillaments)
    % ----------------------------------------------------------

% Relaxed duckweed mask, helps pick up unusually coloured duckweed in early
% growth

if duckweedArea_initial > 150
    % ---------- Filament removal branch ----------
    Hmin = 0.52; Hmax = 0.63; Smin = 0.30; Smax = 1;

    % HS problem region
    HS_only = (H >= Hmin & H <= Hmax & S >= Smin & S <= Smax) & mask;

    % Known duckweed support
    DW_support = (H <= Hmin | (H <= Hmax & S >= 0.41)) & mask;

    % Exclusive HS-only pixels, remove all pixels that we know are duckweed
    HS_only = HS_only & ~DW_support & ~problematicMask;
    
    HSV_safe = duckweedMask_raw & ... 
           ((H > 0.25 & H <= 0.52 & S > 0.22) | ...
            (H > 0.52 & H <= 0.63 & S >= 0.33 & V < 0.9706));

    HS_only = HS_only & ~HSV_safe;

    % Thickness-based core detection
    coreMask = bwdist(~(DW_support & duckweedMask_raw)) >= 7;
    duckweedCore = imreconstruct(coreMask, DW_support);

    % Pixels to remove (filaments)
    rejectMask = HS_only & ~duckweedCore;

else
    % ---------- Small dish branch: no filaments ----------
    rejectMask = false(size(mask));  % nothing to reject
end

% ---------- Adjust duckweed mask with relaxed V in inner circle ----------
BW_inner_boost =  ( (H > 0.25 & H <= 0.52 & S > 0.22 & V < 0.9176) | ...
      (H > 0.52 & H <= 0.66 & S >= 0.30 & S <= 1 & ...
          ((innerCircleMask & V <= 0.96) | (~innerCircleMask & V < 0.9176)) ) | ...
      (innerCircleMask & H > 0.52 & H < 0.64 & S < 0.30 & V < 0.8) ...
    ) & mask;

BW_boost = BW_inner_boost & innerCircleMask;
% Apply filament removal (rejectMask is false for small dishes)
BW_final = (BW_boost | duckweedMask_raw) & ~rejectMask;

% Create count with no filament removal
BW_final_NoRemoval = (BW_boost | duckweedMask_raw);

% Create count with no removal or inner circle boost (need to keep same
% bounds, as increasing bounds will make background not count
BW_final_HSVOnly = duckweedMask_raw;

% Ensure no rejected pixels are within the problem pixel mask
BW_problematic = problematicMask & ~rejectMask;

% Optional morphological opening
BW_final = imopen(BW_final, strel('disk', seRadius));
BW_final_NoRemoval = imopen(BW_final_NoRemoval, strel('disk', seRadius));
BW_final_HSVOnly = imopen(BW_final_HSVOnly, strel('disk', seRadius));

% Compute duckweed area
pxCount = sum(BW_final(:));
duckweedArea(k) = pxCount * px2mm2;

pxCount_NoRemoval = sum(BW_final_NoRemoval(:));
duckweedArea_NoRemoval(k) = pxCount_NoRemoval * px2mm2;

pxCount_HSVOnly = sum(BW_final_HSVOnly(:));
duckweedArea_HSVOnly(k) = pxCount_HSVOnly * px2mm2;

pxCount_problematic = sum(BW_problematic(:));
problematicArea(k)  = pxCount_problematic * px2mm2;

% Add to global duckweed mask
BW_total = BW_total | BW_final;
BW_problematic_total = BW_problematic_total | BW_problematic;

% Add to global reject mask
BW_reject_total = BW_reject_total | (rejectMask & mask);
BW_combined = BW_combined | BW_final;

end

overK = find(duckweedArea_HSVOnly > 962.11);
if ~isempty(overK)
    warning('%s image %d: dishes %s exceed the well area.', dayName, iImg, mat2str(overK'));
end

% Save results

dishIDs = compose("%03d-%d", iImg, (1:numDishes)');

tempResults = table( ...
    dishIDs, ...
    repmat(iImg,numDishes,1), ...
    (1:numDishes)', ...
    repmat(dayValue, numDishes, 1), ...
    duckweedArea, ...
    duckweedArea_NoRemoval, ...
    duckweedArea_HSVOnly, ...
    grayArea_Dual, ...
    grayArea_Single, ...
    problematicArea, ...
    'VariableNames', results.Properties.VariableNames ...
);

results = [results; tempResults];
% --------------------------------------------------------------
% EXPORT RESULTS
% --------------------------------------------------------------

end
end

resultsFile = 'ImprovingStrainSelection_duckweed_results.mat';  

save(resultsFile, 'results');

writetable(results, 'ImprovingStrainSelection_duckweed_results.csv')