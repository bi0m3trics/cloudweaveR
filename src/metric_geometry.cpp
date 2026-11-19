#include <Rcpp.h>
#include <RcppEigen.h>
#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>
#include "nanoflann.h"
#ifdef _OPENMP
#include <omp.h>
#endif

namespace metric_geometry {
struct Cloud {
  const Rcpp::NumericMatrix& xyz;
  size_t kdtree_get_point_count() const { return xyz.nrow(); }
  double kdtree_get_pt(size_t i, size_t j) const { return xyz(i, j); }
  template<class BoundingBox> bool kdtree_get_bbox(BoundingBox&) const {
    return false;
  }
};

using Tree = nanoflann::KDTreeSingleIndexAdaptor<
  nanoflann::L2_Simple_Adaptor<double, Cloud>, Cloud, 3, size_t>;
}

// ScanSect-compatible deterministic metric covariance features. Neighborhoods
// include the query, use an inclusive Euclidean radius, and retain the lowest
// source indices when max_neighbors is reached.
extern "C" SEXP pn_metric_geometry(
    SEXP points,
    SEXP search_radius,
    SEXP minimum_neighbors,
    SEXP maximum_neighbors,
    SEXP workers) {
  BEGIN_RCPP
  Rcpp::NumericMatrix xyz(points);
  const int n = xyz.nrow();
  const double radius = Rcpp::as<double>(search_radius);
  const int min_neighbors = Rcpp::as<int>(minimum_neighbors);
  const int max_neighbors = Rcpp::as<int>(maximum_neighbors);
  const int threads = Rcpp::as<int>(workers);
  if (xyz.ncol() != 3 || n < 1 || !std::isfinite(radius) || radius <= 0 ||
      min_neighbors < 1 || max_neighbors < min_neighbors || threads < 1) {
    Rcpp::stop("Invalid metric geometry coordinates or configuration");
  }
  for (double value : xyz) {
    if (!std::isfinite(value)) Rcpp::stop("Nonfinite metric geometry coordinate");
  }

  metric_geometry::Cloud cloud{xyz};
  metric_geometry::Tree tree(
    3, cloud, nanoflann::KDTreeSingleIndexAdaptorParams(16));
  tree.buildIndex();
  const double squared_radius = std::nextafter(
    radius * radius, std::numeric_limits<double>::infinity());
  Rcpp::NumericMatrix result(n, 10);
  double* output = REAL(result);

  #pragma omp parallel for num_threads(threads) schedule(static)
  for (int i = 0; i < n; ++i) {
    std::vector<nanoflann::ResultItem<size_t, double>> found;
    const double query[3] = {xyz(i, 0), xyz(i, 1), xyz(i, 2)};
    tree.radiusSearch(
      query, squared_radius, found, nanoflann::SearchParameters(0, false));
    std::vector<size_t> neighbors;
    neighbors.reserve(found.size());
    for (const auto& item : found) neighbors.push_back(item.first);
    std::sort(neighbors.begin(), neighbors.end());
    if (static_cast<int>(neighbors.size()) > max_neighbors) {
      neighbors.resize(max_neighbors);
    }
    output[i + 5 * n] = static_cast<double>(neighbors.size());
    if (static_cast<int>(neighbors.size()) < min_neighbors) continue;

    Eigen::Vector3d mean = Eigen::Vector3d::Zero();
    for (size_t index : neighbors) {
      mean += Eigen::Vector3d(xyz(index, 0), xyz(index, 1), xyz(index, 2));
    }
    mean /= static_cast<double>(neighbors.size());
    Eigen::Matrix3d covariance = Eigen::Matrix3d::Zero();
    for (size_t index : neighbors) {
      const Eigen::Vector3d centered(
        xyz(index, 0) - mean[0],
        xyz(index, 1) - mean[1],
        xyz(index, 2) - mean[2]);
      covariance.noalias() += centered * centered.transpose();
    }
    covariance /= static_cast<double>(neighbors.size());
    Eigen::SelfAdjointEigenSolver<Eigen::Matrix3d> solver;
    solver.compute(covariance, Eigen::ComputeEigenvectors);
    if (solver.info() != Eigen::Success) continue;
    const auto values = solver.eigenvalues();
    const double largest = std::max(0.0, values[2]);
    const double middle = std::max(0.0, values[1]);
    const double smallest = std::max(0.0, values[0]);
    if (largest <= std::numeric_limits<double>::epsilon()) continue;
    Eigen::Vector3d normal = solver.eigenvectors().col(0);
    const double sign_tolerance = 1e-12;
    if (normal[2] < -sign_tolerance ||
        (std::abs(normal[2]) <= sign_tolerance && normal[0] < -sign_tolerance) ||
        (std::abs(normal[2]) <= sign_tolerance &&
         std::abs(normal[0]) <= sign_tolerance && normal[1] < 0.0)) {
      normal = -normal;
    }
    const auto clamp = [](double value) {
      return std::max(0.0, std::min(1.0, value));
    };
    output[i] = clamp(1.0 - std::abs(normal[2]));
    output[i + n] = clamp((largest - middle) / largest);
    output[i + 2 * n] = clamp((largest - smallest) / largest);
    output[i + 3 * n] = clamp((middle - smallest) / largest);
    output[i + 4 * n] = clamp(smallest / largest);
    output[i + 6 * n] = normal[0];
    output[i + 7 * n] = normal[1];
    output[i + 8 * n] = normal[2];
    output[i + 9 * n] = 1.0;
  }
  Rcpp::colnames(result) = Rcpp::CharacterVector::create(
    "Verticality", "Linearity", "Anisotropy", "Planarity", "Sphericity",
    "NeighborCount", "Nx", "Ny", "Nz", "GeometryValid");
  return result;
  END_RCPP
}

