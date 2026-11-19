#ifndef CLOUDWEAVER_STABLE_KNN_RESULT_H
#define CLOUDWEAVER_STABLE_KNN_RESULT_H
#include <algorithm>
#include <cstddef>
#include <limits>
#include <vector>

// nanoflann's sorted-array KNNResultSet shifts up to k entries for every
// candidate. Forest crops ask for 16,384 neighbors. A bounded max-heap avoids
// those shifts while retaining the old collector's exact traversal and ties.
namespace cloudweaver {
class StableKNNResultSet {
    struct Entry { double distance; std::size_t index, arrival; };
    struct Less {
        bool operator()(const Entry& a, const Entry& b) const {
            if (a.distance != b.distance) return a.distance < b.distance;
#ifdef NANOFLANN_FIRST_MATCH
            return a.index < b.index;
#else
            // The original insertion sort preserves encounter order for ties.
            return a.arrival < b.arrival;
#endif
        }
    };
    std::size_t capacity_, arrivals_ = 0;
    std::vector<Entry> entries_;
public:
    explicit StableKNNResultSet(std::size_t capacity) : capacity_(capacity) {
        entries_.reserve(capacity);
    }
    std::size_t size() const { return entries_.size(); }
    bool empty() const { return entries_.empty(); }
    bool full() const { return entries_.size() == capacity_; }
    double worstDist() const {
        return full() ? entries_.front().distance : std::numeric_limits<double>::max();
    }
    bool addPoint(double distance, std::size_t index) {
        const Entry item{distance, index, arrivals_++};
        if (!full()) {
            entries_.push_back(item);
            std::push_heap(entries_.begin(), entries_.end(), Less{});
        } else if (Less{}(item, entries_.front())) {
            std::pop_heap(entries_.begin(), entries_.end(), Less{});
            entries_.back() = item;
            std::push_heap(entries_.begin(), entries_.end(), Less{});
        }
        return true;
    }
    void sort() { std::sort(entries_.begin(), entries_.end(), Less{}); }
    void copyTo(std::size_t* indices, double* distances) const {
        for (std::size_t i = 0; i < entries_.size(); ++i) {
            indices[i] = entries_[i].index;
            distances[i] = entries_[i].distance;
        }
    }
};
template<class Tree>
std::size_t exact_knn(const Tree& tree, const double* query, std::size_t k,
                      std::size_t* indices, double* distances) {
    if (k < 64) return tree.knnSearch(query, k, indices, distances);
    StableKNNResultSet result(k);
    tree.findNeighbors(result, query);
    result.copyTo(indices, distances);
    return result.size();
}
}
#endif
