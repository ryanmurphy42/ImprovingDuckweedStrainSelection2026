load('HSV_DuckSamples.mat', 'HSVDuckSamples');
load('HSV_BackSamples.mat', 'HSVBackSamples');
load('HSV_ProbSamples.mat','HSVProbSamples');

%%
% ---- HS scatter plot: Healthy vs Background vs Unhealthy Duckweed ----

% Load saved HSV samples
load('HSV_DuckSamples.mat', 'HSVDuckSamples');
load('HSV_BackSamples.mat', 'HSVBackSamples');
load('HSV_ProbSamples.mat', 'HSVProbSamples');

% Extract Hue and Saturation
H_duck = HSVDuckSamples(:,1);
S_duck = HSVDuckSamples(:,2);

H_back = HSVBackSamples(:,1);
S_back = HSVBackSamples(:,2);

H_prob = HSVProbSamples(:,1);
S_prob = HSVProbSamples(:,2);

% Define HS region of interest
Hmin = 0.52;
Hmax = 0.63;
Smin = 0.2;
Smax = 1;

% Create scatter plot
figure;
hold on;

% Healthy Duckweed (green circles)
h1 = scatter(H_duck, S_duck, 10, 'g', 'filled', ...
    'MarkerFaceAlpha', 0.5, 'Marker', 'o');

% Background (blue triangles)
h2 = scatter(H_back, S_back, 10, 'b', 'filled', ...
    'MarkerFaceAlpha', 0.5, 'Marker', '^');

% Unhealthy Duckweed (black squares)
h3 = scatter(H_prob, S_prob, 12, 'k', 'filled', ...
    'MarkerFaceAlpha', 0.5, 'Marker', 's');

% HS region of interest
rectangle('Position', [Hmin Smin Hmax-Hmin Smax-Smin], ...
          'EdgeColor', 'k', 'LineWidth', 2);

% Axis labels
xlabel('Hue');
ylabel('Saturation');

% Axis limits and grid
xlim([0 1]);
ylim([0 1]);
grid on;

% Thin black border
ax = gca;
box on;
ax.LineWidth = 0.75;

% Legend
lgd = legend([h1 h2 h3], ...
    {'Growing', 'Background', 'Non-growing'});

lgd.Units = 'normalized';
lgd.Position = [ ...
    0.90 - lgd.Position(3), ...
    0.915 - lgd.Position(4), ...
    lgd.Position(3), ...
    lgd.Position(4)];

% Export as vector PDF
exportgraphics(gcf, 'HS_scatter_plot.pdf', 'ContentType', 'vector');



%%
% Extract V values from the HS overlap region
Hmin = 0.52; Hmax = 0.63;
Smin = 0.20; Smax = 1;

H_duck = HSVDuckSamples(:,1);
S_duck = HSVDuckSamples(:,2);
V_duck = HSVDuckSamples(:,3);

H_back = HSVBackSamples(:,1);
S_back = HSVBackSamples(:,2);
V_back = HSVBackSamples(:,3);

mask_duck = H_duck >= Hmin & H_duck <= Hmax & S_duck >= Smin & S_duck <= Smax;
mask_back = H_back >= Hmin & H_back <= Hmax & S_back >= Smin & S_back <= Smax;

V_pos = V_duck(mask_duck);   % positive class = duckweed
V_neg = V_back(mask_back);   % negative class = background

scores = [V_pos; V_neg];
labels = [ones(numel(V_pos), 1); zeros(numel(V_neg), 1)];

% Negate because lower V = duckweed in the overlap region
[X, Y, T, AUC] = perfcurve(labels, -scores, 1);

% ============================================================
% Plot ROC curve and mark chosen V threshold
% ============================================================

figure;

plot(X, Y, 'LineWidth', 2, 'Color', [0 0.447 0.741]);
hold on;

% Chosen V threshold
Vthr = 0.9706;

% Calculate the ROC coordinates for the chosen threshold
TPR = mean(V_pos < Vthr);
FPR = mean(V_neg < Vthr);

% Mark the selected point
plot(FPR, TPR, 'ro', ...
    'MarkerSize', 8, ...
    'MarkerFaceColor', 'r');

xlabel('Incorrectly Classified Background');
ylabel('Correctly Classified Duckweed');

title(sprintf('ROC Curve (AUC = %.3f)', AUC));

legend('ROC Curve', ...
    sprintf('Chosen V threshold = %.4f', Vthr), ...
    'Location', 'southeast');

grid on;
xlim([0 1]);
ylim([0 1]);

exportgraphics(gcf, 'HSV_ROC.pdf', 'ContentType', 'vector');

%% HSV_ROC_analysis.m
% ROC analysis of V for separating duckweed from background INSIDE the
% hue-saturation overlap box (Figure 2a / 2b).
%
% Rule being validated (inside the box only):   duckweed if  V < Vthr
% Box:   Hmin < H <= Hmax   and   Smin <= S <= Smax
%
% Inputs (columns):  [H S V]  or  [H S V imageIndex]
%   HSV_DuckSamples.mat -> HSVDuckSamples
%   HSV_BackSamples.mat -> HSVBackSamples
%   (optional) unhealthy-duckweed samples, see settings below
%
% The cutoff minimises   lambda*FPR + (1 - TPR)
% so lambda > 1 penalises background called duckweed more than duckweed
% called background. Local functions are at the end of the file (R2016b+).

clear; clc; rng(1);

% ---------------- Settings ----------------
Hmin = 0.52;   % exclusive (H = 0.52 belongs to band 1, which has no V test)
Hmax = 0.63;   % inclusive
Smin = 0.20;   % inclusive
Smax = 1.00;   % top of the extended box. The rule has no upper S limit,
               % so keep 1 unless Table 2 is given one.

lambda  = 5;                  % cost of a background pixel called duckweed,
                              % relative to a missed duckweed pixel
                              % (include class imbalance, see notes)
lamSens = [1 2 5 10 20 50];   % sensitivity table
Vref    = []; 
nBoot   = 2000;               % bootstrap replicates (resampling images)

useUnhealthy  = true;                        % add unhealthy-duckweed samples
unhealthyFile = 'HSV_ProbSamples.mat';  % <- adjust
unhealthyVar  = 'HSV_ProbSamples';       % <- adjust
% Set useUnhealthy = false if HSVDuckSamples already contains them.

% ---------------- Load ----------------
load('HSV_DuckSamples.mat', 'HSVDuckSamples');
load('HSV_BackSamples.mat', 'HSVBackSamples');
duck = HSVDuckSamples;
back = HSVBackSamples;

if useUnhealthy
    if isfile(unhealthyFile)
        tmp = load(unhealthyFile, unhealthyVar);
        U = tmp.(unhealthyVar);
        assert(size(U,2) == size(duck,2), ...
            'Unhealthy samples must have the same columns as HSVDuckSamples.');
        duck = [duck; U];
    else
        warning('Unhealthy sample file not found; positives are healthy samples only.');
    end
end

% ---------------- Restrict to the box ----------------
inBox = @(M) M(:,1) > Hmin & M(:,1) <= Hmax & M(:,2) >= Smin & M(:,2) <= Smax;
mDuck = inBox(duck);
mBack = inBox(back);

Vpos = duck(mDuck, 3);   % positive class = duckweed
Vneg = back(mBack, 3);   % negative class = background
nPos = numel(Vpos);
nNeg = numel(Vneg);
fprintf('In box: %d duckweed, %d background (of %d and %d sampled)\n', ...
        nPos, nNeg, size(duck,1), size(back,1));

% Image index for cluster bootstrap
if size(duck,2) >= 4 && size(back,2) >= 4
    idPos = duck(mDuck, 4);
    idNeg = back(mBack, 4);
else
    warning(['No image index (column 4). Bootstrap treats every pixel as ' ...
             'independent, so intervals will be too narrow.']);
    idPos = (1:nPos)';
    idNeg = nPos + (1:nNeg)';
end

% ---------------- ROC and selected cutoff ----------------
[thr, fpr, tpr, u] = rocByV(Vpos, Vneg);   % rule: duckweed if V < thr
AUC = trapz(fpr, tpr);

[Vthr, iSel] = chooseCut(thr, fpr, tpr, lambda);
kMax = floor(Vthr*255);   % 8-bit images: V < Vthr  <=>  max(R,G,B) <= kMax

[~, ciT] = binofit(round(tpr(iSel)*nPos), nPos);   % pixel-level (optimistic)
[~, ciF] = binofit(round(fpr(iSel)*nNeg), nNeg);

% ---------------- Bootstrap by image ----------------
ids = unique([idPos; idNeg]);
posIdx = cell(numel(ids), 1);
negIdx = cell(numel(ids), 1);
for g = 1:numel(ids)
    posIdx{g} = find(idPos == ids(g));
    negIdx{g} = find(idNeg == ids(g));
end

thrB = nan(nBoot,1);                         % re-selected cutoff
tprF = nan(nBoot,1); fprF = nan(nBoot,1);    % performance of the fixed Vthr
for b = 1:nBoot
    pick = randi(numel(ids), numel(ids), 1);
    vp = Vpos(vertcat(posIdx{pick}));
    vn = Vneg(vertcat(negIdx{pick}));
    if isempty(vp) || isempty(vn), continue; end
    [t_, f_, p_] = rocByV(vp, vn);
    thrB(b) = chooseCut(t_, f_, p_, lambda);
    tprF(b) = mean(vp < Vthr);
    fprF(b) = mean(vn < Vthr);
end
ci95 = @(x) prctile(x, [2.5 97.5]);

fprintf('\nlambda = %g\n', lambda);
fprintf('Chosen cutoff: V < %.4f  (max(R,G,B) <= %d on the 8-bit scale)\n', Vthr, kMax);
fprintf('TPR = %.3f  [binomial 95%% CI %.3f-%.3f]  [image bootstrap %.3f-%.3f]\n', ...
        tpr(iSel), ciT(1), ciT(2), ci95(tprF));
fprintf('FPR = %.3f  [binomial 95%% CI %.3f-%.3f]  [image bootstrap %.3f-%.3f]\n', ...
        fpr(iSel), ciF(1), ciF(2), ci95(fprF));
fprintf('Bootstrap 95%% interval for the re-selected cutoff: %.4f-%.4f\n', ci95(thrB));
fprintf('AUC = %.3f\n', AUC);

% ---------------- Sensitivity to lambda ----------------
fprintf('\n lambda   Vthr    maxRGB   FPR     TPR\n');
for q = 1:numel(lamSens)
    [Vq, iq] = chooseCut(thr, fpr, tpr, lamSens(q));
    fprintf(' %6g  %.4f  %5d   %.3f   %.3f\n', ...
            lamSens(q), Vq, floor(Vq*255), fpr(iq), tpr(iq));
end

% ---------------- Which lambdas justify the current cutoff? ----------------
if ~isempty(Vref)
    jRef = 1 + nnz(u < Vref);          % vertex equivalent to "V < Vref"
    fprRef = fpr(jRef);  tprRef = tpr(jRef);
    lamGrid = logspace(-1, 2, 400);
    optIdx = zeros(size(lamGrid));
    for q = 1:numel(lamGrid)
        [~, optIdx(q)] = min(lamGrid(q)*fpr + (1 - tpr));
    end
    lamOK = lamGrid(optIdx == jRef);
    fprintf('\nV < %.4f gives FPR = %.3f, TPR = %.3f. ', Vref, fprRef, tprRef);
    if isempty(lamOK)
        fprintf('It is not optimal for any lambda in [0.1, 100].\n');
    else
        fprintf('It is optimal for lambda in [%.2f, %.2f].\n', min(lamOK), max(lamOK));
    end
end

% ---------------- Figure: ROC ----------------
f1 = figure;
plot(fpr, tpr, 'LineWidth', 2, 'Color', [0 0.447 0.741]); hold on;
plot(fpr(iSel), tpr(iSel), 'o', 'MarkerSize', 8, 'MarkerFaceColor', [0.85 0.33 0.10], ...
     'MarkerEdgeColor', 'k');
legendText = {'ROC', sprintf('Chosen: V < %.4f (\\lambda = %g)', Vthr, lambda)};
if ~isempty(Vref)
    plot(fprRef, tprRef, 's', 'MarkerSize', 8, 'MarkerFaceColor', [0.93 0.69 0.13], ...
         'MarkerEdgeColor', 'k');
    legendText{end+1} = sprintf('Current: V < %.4f', Vref);
end
xlabel('Fraction of background classified as duckweed');
ylabel('Fraction of duckweed correctly classified');
title(sprintf('ROC Curve (AUC = %.3f)', AUC));
legend(legendText, 'Location', 'southeast');
grid on; xlim([0 1]); ylim([0 1]);
exportgraphics(f1, 'HSV_ROC.pdf', 'ContentType', 'vector');

% ---------------- Figure: V distributions inside the box ----------------
f2 = figure;
histogram(Vpos, 'BinWidth', 1/255, 'Normalization', 'pdf', 'FaceColor', [0.2 0.7 0.2]); hold on;
histogram(Vneg, 'BinWidth', 1/255, 'Normalization', 'pdf', 'FaceColor', [0 0.447 0.741]);
xline(Vthr, 'k--', 'LineWidth', 1.5);
xlabel('V'); ylabel('Probability density');
legend({'Duckweed', 'Background', 'Chosen cutoff'}, 'Location', 'northwest');
title('V inside the overlap box');
exportgraphics(f2, 'HSV_V_distributions.pdf', 'ContentType', 'vector');

% ---------------- Local functions ----------------
function [thr, fpr, tpr, u] = rocByV(Vpos, Vneg)
% Candidate cutoffs are midpoints between consecutive distinct V values.
% Rule: duckweed if V < thr. thr(1) classifies nothing as duckweed,
% thr(end) classifies everything as duckweed.
    u   = unique([Vpos(:); Vneg(:)]);
    thr = [u(1) - 1e-6; (u(1:end-1) + u(2:end))/2; u(end) + 1e-6];
    edges = [-1; thr]';
    tpr = cumsum(histcounts(Vpos, edges))' / numel(Vpos);
    fpr = cumsum(histcounts(Vneg, edges))' / numel(Vneg);
end

function [Vthr, i] = chooseCut(thr, fpr, tpr, lambda)
% Minimise lambda*FPR + (1 - TPR). Ties go to the lowest cutoff (lowest FPR).
    [~, i] = min(lambda*fpr + (1 - tpr));
    Vthr = thr(i);
end

%%
% Area 6 finding a V

% Load HSV samples

load('HSV_DuckSamples.mat', 'HSVDuckSamples');
load('HSV_ProbSamples.mat', 'HSVProbSamples');
load('HSV_BackSamples.mat', 'HSVBackSamples');

% Extract H, S, V

H_duck = [HSVDuckSamples(:,1); HSVProbSamples(:,1)];
S_duck = [HSVDuckSamples(:,2); HSVProbSamples(:,2)];
V_duck = [HSVDuckSamples(:,3); HSVProbSamples(:,3)];

H_back = HSVBackSamples(:,1);
S_back = HSVBackSamples(:,2);
V_back = HSVBackSamples(:,3);

Area6 = (H_duck >= 0.52) & (H_duck < 0.63) & ...
        (S_duck < 0.20);

nArea6 = sum(Area6);

fprintf('Area Below Confusion Box: %d pixels\n', nArea6);


% Area 6 conditions for duckweed
Area6_duck = (H_duck >= 0.52) & (H_duck < 0.63) & ...
             (S_duck < 0.20);

% Area 6 conditions for background
Area6_back = (H_back >= 0.52) & (H_back < 0.63) & ...
             (S_back < 0.20);

% Extract only the V values in Area 6
V_duck_Area6 = V_duck(Area6_duck);
V_back_Area6 = V_back(Area6_back);

% Number of pixels
fprintf('Area Below Confusion Box duckweed: %d pixels\n', length(V_duck_Area6));
fprintf('Area Below Confusion Box background: %d pixels\n', length(V_back_Area6));

% Plot histograms
figure;
hold on;

histogram(V_duck_Area6, 50);
histogram(V_back_Area6, 50);

% Choosing .85, not any other way to choose a good value and this is a
% decent mid point

xlabel('Value (V)');
ylabel('Proportion of pixels');
title('V Distribution of Duckweed and Background Pixels in Area Below Confusion Box');

legend('Duckweed', 'Background');
grid on;

hold off;


%%
% DUCKWEED SAMPLING CODE: Change I to change what image is sampled.


%%
% HSV duckweed sample code
hold on;

I = imread('DSC_0716.JPG');
imshow(I);
title('Draw a box around region of interest');
roi = drawrectangle;
roiPos = round(roi.Position);

clear HSVsamples

crop = imcrop(I, roiPos);
HSVcrop = rgb2hsv(crop);

figure;
imshow(crop, 'InitialMagnification', 700);
title('Click pixels in cropped image. Press ENTER when done.');

[x, y] = ginput();

for k = 1:length(x)
    row = round(y(k));
    col = round(x(k));
    HSVsamples(k,:) = squeeze(HSVcrop(row, col, :))';
end


if exist('HSV_DuckSamples.mat','file')
    load('HSV_DuckSamples.mat','HSVDuckSamples')
    HSVDuckSamples = [HSVDuckSamples; HSVsamples];
else
    HSVDuckSamples = HSVsamples;
end

save('HSV_DuckSamples.mat','HSVDuckSamples')

for k = 1:length(x)
    row = round(y(k));
    col = round(x(k));

    h = HSVcrop(row, col, 1);
    s = HSVcrop(row, col, 2);
    v = HSVcrop(row, col, 3);

    HSVsamples(k,:) = [h s v];

    fprintf('Pixel %2d @ (row=%4d, col=%4d):  H = %.4f,  S = %.4f,  V = %.4f\n', ...
            k, row, col, h, s, v);
end


%%
% HSV samples of background
I = imread('DSC_0725.JPG');
imshow(I);
title('Draw a box around region of interest');
roi = drawrectangle;
roiPos = round(roi.Position);

clear HSVsamples

crop = imcrop(I, roiPos);
HSVcrop = rgb2hsv(crop);

figure;
imshow(crop, 'InitialMagnification', 700);
title('Click pixels in cropped image. Press ENTER when done.');

[x, y] = ginput();

for k = 1:length(x)
    row = round(y(k));
    col = round(x(k));
    HSVsamples(k,:) = squeeze(HSVcrop(row, col, :))';
end


if exist('HSV_BackSamples.mat','file')
    load('HSV_BackSamples.mat','HSVBackSamples')
    HSVBackSamples = [HSVBackSamples; HSVsamples];
else
    HSVBackSamples = HSVsamples;
end

save('HSV_BackSamples.mat','HSVBackSamples')


for k = 1:length(x)
    row = round(y(k));
    col = round(x(k));

    h = HSVcrop(row, col, 1);
    s = HSVcrop(row, col, 2);
    v = HSVcrop(row, col, 3);

    HSVsamples(k,:) = [h s v];

    fprintf('Pixel %2d @ (row=%4d, col=%4d):  H = %.4f,  S = %.4f,  V = %.4f\n', ...
            k, row, col, h, s, v);
end

%%
% Problematic duckweed sample code
hold on;

I = imread('DSC_0716.JPG');
imshow(I);
title('Draw a box around region of interest');
roi = drawrectangle;
roiPos = round(roi.Position);

clear HSVsamples

crop = imcrop(I, roiPos);
HSVcrop = rgb2hsv(crop);

figure;
imshow(crop, 'InitialMagnification', 700);
title('Click pixels in cropped image. Press ENTER when done.');

[x, y] = ginput();

for k = 1:length(x)
    row = round(y(k));
    col = round(x(k));
    HSVsamples(k,:) = squeeze(HSVcrop(row, col, :))';
end


if exist('HSV_ProbSamples.mat','file')
    load('HSV_ProbSamples.mat','HSVProbSamples')
    HSVProbSamples = [HSVProbSamples; HSVsamples];
else
    HSVProbSamples = HSVsamples;
end

save('HSV_ProbSamples.mat','HSVProbSamples')

for k = 1:length(x)
    row = round(y(k));
    col = round(x(k));

    h = HSVcrop(row, col, 1);
    s = HSVcrop(row, col, 2);
    v = HSVcrop(row, col, 3);

    HSVsamples(k,:) = [h s v];

    fprintf('Pixel %2d @ (row=%4d, col=%4d):  H = %.4f,  S = %.4f,  V = %.4f\n', ...
            k, row, col, h, s, v);
end