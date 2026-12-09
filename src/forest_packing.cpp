#include <Rcpp.h>
#include <algorithm>
#include <limits>

// Pack the B x N x 3 positions and B x C x N features consumed by PointNeXt.
// Each crop keeps its original KNN order, including repeated padding rows.
extern "C" SEXP pn_pack_forest_crops(SEXP coords, SEXP features, SEXP crops,
                                     SEXP channels, SEXP centers, SEXP scales) {
    BEGIN_RCPP
    using namespace Rcpp;
    NumericMatrix xyz(coords), data(features);
    List indices(crops);
    IntegerVector coordinate_channels(channels);
    NumericVector center(centers), scale(scales);
    const int batches = indices.size(), cols = data.ncol();
    if (!batches || xyz.ncol() != 3 || data.nrow() != xyz.nrow() ||
        !cols || center.size() != cols || scale.size() != cols ||
        (coordinate_channels.size() != 0 && coordinate_channels.size() != 3))
        stop("Invalid forest batch schema");
    const R_xlen_t points = Rf_xlength(indices[0]);
    if (!points || points > R_XLEN_T_MAX / batches / std::max(3, cols))
        stop("Invalid forest crop size");
    std::vector<int> axis(cols, -1);
    for (int j = 0; j < coordinate_channels.size(); ++j) {
        int channel = coordinate_channels[j];
        if (channel < 1 || channel > cols || axis[channel - 1] != -1)
            stop("Invalid forest coordinate channel");
        axis[channel - 1] = j;
    }
    NumericVector positions(no_init(batches * points * 3));
    NumericVector values(no_init(batches * points * cols));
    positions.attr("dim") = IntegerVector::create(batches, points, 3);
    values.attr("dim") = IntegerVector::create(batches, cols, points);
    for (int b = 0; b < batches; ++b) {
        IntegerVector ids = indices[b];
        if (ids.size() != points) stop("Inconsistent forest crop size");
        float mean[3] = {};
        for (int id : ids) {
            if (id < 1 || id > xyz.nrow()) stop("Invalid forest point index");
            for (int j = 0; j < 3; ++j) mean[j] += static_cast<float>(xyz(id - 1, j));
        }
        for (float& m : mean) m /= points;
        for (R_xlen_t i = 0; i < points; ++i) {
            int row = ids[i] - 1;
            float local[3];
            for (int j = 0; j < 3; ++j) {
                local[j] = static_cast<float>(xyz(row, j)) - mean[j];
                positions[b + batches * (i + points * j)] = local[j];
            }
            for (int c = 0; c < cols; ++c) {
                double value = axis[c] < 0 ? data(row, c) : local[axis[c]];
                values[b + batches * (c + cols * i)] = (value - center[c]) / scale[c];
            }
        }
    }
    return List::create(_["x"] = positions, _["f"] = values);
    END_RCPP
}
