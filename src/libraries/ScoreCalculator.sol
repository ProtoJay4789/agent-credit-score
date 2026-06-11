// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title ScoreCalculator
 * @notice Pure calculation library for AI agent credit scoring
 * @dev Contains all scoring dimension calculations as pure functions
 *      Each dimension produces a score from 0-100 which is then weighted
 *      to produce the final 0-850 credit score.
 *
 *      Score Dimensions and Weights:
 *      - Payment Timeliness:  30% (weight: 30)
 *      - Utilization Ratio:   25% (weight: 25)
 *      - Payment Consistency: 20% (weight: 20)
 *      - Portfolio Diversity: 15% (weight: 15)
 *      - Recovery Behavior:   10% (weight: 10)
 *
 *      Each dimension score is 0-100, then:
 *      totalScore = sum(dimScore * weight) / 100 * 8.5
 *      This maps 0-100 per dimension to 0-850 final score.
 */
library ScoreCalculator {

    /// @dev Maximum possible credit score
    uint256 public constant MAX_SCORE = 850;

    /// @dev Scaling factor: each dimension is 0-100, weighted sum maps to 0-850
    uint256 public constant SCALE_FACTOR = 85;

    /// @dev Weight denominators (weights sum to 100)
    uint256 public constant WEIGHT_TIMELINESS = 30;
    uint256 public constant WEIGHT_UTILIZATION = 25;
    uint256 public constant WEIGHT_CONSISTENCY = 20;
    uint256 public constant WEIGHT_DIVERSITY = 15;
    uint256 public constant WEIGHT_RECOVERY = 10;
    uint256 public constant TOTAL_WEIGHT = 100;

    /**
     * @notice Calculate the payment timeliness score
     * @dev Score based on ratio of on-time payments to total payments.
     *      Late payments penalize at 50% rate, missed at 100%.
     *      Formula: onTime / (onTime + late*0.5 + missed) * 100
     * @param onTime Number of on-time payments
     * @param late Number of late payments
     * @param missed Number of missed payments
     * @return score Timeliness score from 0-100
     */
    function calculateTimelinessScore(
        uint256 onTime,
        uint256 late,
        uint256 missed
    ) public pure returns (uint256 score) {
        uint256 total = onTime + late + missed;
        if (total == 0) {
            return 0;
        }

        // On-time payments contribute fully, late at 50%, missed at 0%
        uint256 weightedPayments = onTime + (late / 2);
        score = (weightedPayments * 100) / total;
    }

    /**
     * @notice Calculate the utilization ratio score
     * @dev Optimal utilization is 10-30%. Too low means unused credit,
     *      too high means overextension.
     *      Score peaks at 30% utilization, declines above 70%.
     * @param used Amount of credit used
     * @param available Total available credit
     * @return score Utilization score from 0-100
     */
    function calculateUtilizationScore(
        uint256 used,
        uint256 available
    ) public pure returns (uint256 score) {
        if (available == 0) {
            return 0;
        }

        // Calculate utilization percentage (0-100)
        uint256 utilization = (used * 100) / available;

        if (utilization == 0) {
            // No credit used — low score (agent doesn't use the system)
            return 20;
        } else if (utilization <= 30) {
            // Optimal range: 10-30% — high score
            score = 70 + ((utilization * 30) / 30);
        } else if (utilization <= 50) {
            // Good range: 30-50% — still solid
            score = 100 - ((utilization - 30) * 1);
        } else if (utilization <= 70) {
            // Warning range: 50-70% — declining
            score = 80 - ((utilization - 50) * 3);
        } else {
            // Danger zone: 70-100% — heavy penalty
            uint256 penalty = (utilization - 70) * 2;
            if (penalty >= 20) {
                score = 5;
            } else {
                score = 20 - penalty;
            }
        }
    }

    /**
     * @notice Calculate the payment consistency score
     * @dev Measures how regularly an agent makes payments.
     *      Higher ratio of consistent payments = higher score.
     * @param consistentPayments Number of payments made at consistent intervals
     * @param totalPayments Total number of payments made
     * @return score Consistency score from 0-100
     */
    function calculateConsistencyScore(
        uint256 consistentPayments,
        uint256 totalPayments
    ) public pure returns (uint256 score) {
        if (totalPayments == 0) {
            return 0;
        }

        score = (consistentPayments * 100) / totalPayments;
    }

    /**
     * @notice Calculate the portfolio diversity score
     * @dev Rewards agents that use multiple payment types.
     *      More diverse payment behavior = higher score.
     *      Bonus for using 3+ different payment types.
     * @param uniqueTypes Number of unique payment types used
     * @param totalPayments Total number of payments made
     * @return score Diversity score from 0-100
     */
    function calculateDiversityScore(
        uint256 uniqueTypes,
        uint256 totalPayments
    ) public pure returns (uint256 score) {
        if (totalPayments == 0) {
            return 0;
        }

        // Base diversity from unique types count
        // Max out at 10 unique types
        uint256 typeScore = uniqueTypes * 10;
        if (typeScore > 100) {
            typeScore = 100;
        }

        // Bonus for diversity relative to total payments
        // Agents with more types relative to total get bonus
        uint256 diversityRatio = (uniqueTypes * 100) / totalPayments;
        if (diversityRatio > 50) {
            // Bonus for high diversity ratio
            typeScore = typeScore + 10;
            if (typeScore > 100) {
                typeScore = 100;
            }
        }

        score = typeScore;
    }

    /**
     * @notice Calculate the recovery behavior score
     * @dev Rewards agents that recover from delinquencies.
     *      Higher recovery ratio = higher score.
     *      Agents with no delinquencies get a default good score.
     * @param recovered Number of delinquencies recovered from
     * @param delinquent Total number of delinquencies
     * @return score Recovery score from 0-100
     */
    function calculateRecoveryScore(
        uint256 recovered,
        uint256 delinquent
    ) public pure returns (uint256 score) {
        if (delinquent == 0) {
            // No delinquencies — good behavior, default high score
            return 80;
        }

        score = (recovered * 100) / delinquent;

        // Bonus for high recovery rate
        if (score >= 80) {
            score = 100;
        }
    }

    /**
     * @notice Calculate the total credit score from all dimensions
     * @dev Combines all dimension scores using their weights to produce
     *      a final score on the 0-850 scale.
     *
     *      Formula:
     *      weightedSum = (timeliness * 30) + (utilization * 25) +
     *                    (consistency * 20) + (diversity * 15) +
     *                    (recovery * 10)
     *      totalScore = weightedSum / 100 * 85
     *
     * @param timeliness Score from calculateTimelinessScore (0-100)
     * @param utilization Score from calculateUtilizationScore (0-100)
     * @param consistency Score from calculateConsistencyScore (0-100)
     * @param diversity Score from calculateDiversityScore (0-100)
     * @param recovery Score from calculateRecoveryScore (0-100)
     * @return totalScore Final credit score (0-850)
     */
    function calculateTotalScore(
        uint256 timeliness,
        uint256 utilization,
        uint256 consistency,
        uint256 diversity,
        uint256 recovery
    ) public pure returns (uint256 totalScore) {
        // Calculate weighted sum
        uint256 weightedSum =
            (timeliness * WEIGHT_TIMELINESS) +
            (utilization * WEIGHT_UTILIZATION) +
            (consistency * WEIGHT_CONSISTENCY) +
            (diversity * WEIGHT_DIVERSITY) +
            (recovery * WEIGHT_RECOVERY);

        // Scale to 0-850 range
        // weightedSum is max 100*100 = 10000
        // divided by 100 = 100
        // times 85 = 8500
        // Wait, let me recalculate: max is (100*30 + 100*25 + 100*20 + 100*15 + 100*10) = 10000
        // 10000 / 100 = 100
        // 100 * 85 = 8500 -- that's too high
        // Let me fix: weightedSum / TOTAL_WEIGHT gives 0-100
        // then multiply by (MAX_SCORE / 100) = 8.5
        // Actually: weightedSum / 100 * 85 / 100 ... no
        // weightedSum max = 10000
        // 10000 / 100 = 100 (average score)
        // 100 * 8.5 = 850
        totalScore = (weightedSum * MAX_SCORE) / (TOTAL_WEIGHT * 100);

        // Cap at max score
        if (totalScore > MAX_SCORE) {
            totalScore = MAX_SCORE;
        }
    }
}
