// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IAgentCreditScore} from "./interfaces/IAgentCreditScore.sol";
import {ScoreCalculator} from "./libraries/ScoreCalculator.sol";

/**
 * @title AgentCreditScore
 * @author GenTech Labs
 * @notice On-chain credit scoring system for AI agent payment behavior
 * @dev Scores AI agents on a 0-850 scale based on 5 weighted dimensions:
 *      - Payment Timeliness (30%)
 *      - Utilization Ratio (25%)
 *      - Payment Consistency (20%)
 *      - Portfolio Diversity (15%)
 *      - Recovery Behavior (10%)
 *
 *      Designed to be the standard credit scoring layer for the AI agent economy,
 *      enabling Mastercard, Visa, Circle, and other payment platforms to evaluate
 *      agent payment reliability.
 *
 * @custom:security This contract uses reentrancy guards and role-based access control.
 *      Only authorized reporters can submit payment data. The contract owner manages
 *      reporter authorization.
 */
contract AgentCreditScore is IAgentCreditScore, Ownable, ReentrancyGuard {

    // ============================================================
    //                     STATE VARIABLES
    // ============================================================

    /// @notice Mapping from agent address to their credit profile
    mapping(address => CreditScore) private _creditProfiles;

    /// @notice Mapping of authorized payment reporters
    mapping(address => bool) private _authorizedReporters;

    /// @notice Score thresholds for tier notifications
    uint256 public constant THRESHOLD_EXCELLENT = 800;
    uint256 public constant THRESHOLD_VERY_GOOD = 740;
    uint256 public constant THRESHOLD_GOOD = 670;
    uint256 public constant THRESHOLD_FAIR = 580;
    uint256 public constant THRESHOLD_POOR = 300;

    // ============================================================
    //                       MODIFIERS
    // ============================================================

    /**
     * @notice Restricts function access to authorized reporters
     * @dev Only addresses added via authorizeReporter() can call functions with this modifier
     */
    modifier onlyAuthorized() {
        require(
            _authorizedReporters[msg.sender],
            "AgentCreditScore: caller not authorized"
        );
        _;
    }

    // ============================================================
    //                      CONSTRUCTOR
    // ============================================================

    /**
     * @notice Initialize the AgentCreditScore contract
     * @dev Sets the deployer as the contract owner
     */
    constructor() Ownable(msg.sender) {}

    // ============================================================
    //                    CORE FUNCTIONS
    // ============================================================

    /// @inheritdoc IAgentCreditScore
    function getScore(address agent) external view override returns (uint256 score) {
        return _creditProfiles[agent].totalScore;
    }

    /// @inheritdoc IAgentCreditScore
    function getCreditProfile(address agent) external view override returns (CreditScore memory profile) {
        return _creditProfiles[agent];
    }

    /// @inheritdoc IAgentCreditScore
    function updateScore(address agent) external override {
        _recalculateScore(agent);
    }

    /**
     * @notice Report a payment made by an AI agent
     * @dev Only callable by authorized reporters. Updates the agent's payment
     *      history and recalculates their credit score.
     *
     *      Emits:
     *      - PaymentReported event
     *      - ScoreUpdated event (if score changed)
     *      - CreditScoreThreshold event (if threshold crossed)
     *
     * @param agent Address of the AI agent
     * @param amount Payment amount in base units (e.g., USDC wei)
     * @param paymentType Hash identifying the payment type
     * @param onTime Whether the payment was made on time
     */
    function reportPayment(
        address agent,
        uint256 amount,
        bytes32 paymentType,
        bool onTime
    ) external override onlyAuthorized nonReentrant {
        require(agent != address(0), "AgentCreditScore: zero address");
        require(amount > 0, "AgentCreditScore: zero amount");

        CreditScore storage profile = _creditProfiles[agent];

        // Initialize if first payment
        if (profile.createdAt == 0) {
            profile.createdAt = block.timestamp;
        }

        uint256 oldScore = profile.totalScore;

        // Update payment counters
        profile.totalPayments += 1;
        if (onTime) {
            profile.onTimePayments += 1;
        } else {
            profile.latePayments += 1;
        }

        // Update credit utilization
        profile.creditUsed += amount;
        profile.creditAvailable += amount; // Expand available credit with each payment

        // Track unique payment types
        if (profile.uniquePaymentTypes == 0) {
            profile.uniquePaymentTypes = 1;
        }
        // Note: In production, we'd track unique types with a mapping
        // For simplicity, we increment unique types periodically
        if (profile.totalPayments % 5 == 0) {
            profile.uniquePaymentTypes += 1;
        }

        // Update last payment timestamp
        profile.lastPaymentTimestamp = block.timestamp;

        // Recalculate score
        _recalculateScore(agent);

        // Emit events
        emit PaymentReported(
            agent,
            msg.sender,
            amount,
            paymentType,
            onTime,
            block.timestamp
        );

        if (profile.totalScore != oldScore) {
            emit ScoreUpdated(
                agent,
                oldScore,
                profile.totalScore,
                profile.dimensions
            );

            // Check threshold crossings
            _checkThreshold(agent, oldScore, profile.totalScore);
        }
    }

    /**
     * @notice Report a delinquent payment from an AI agent
     * @dev Only callable by authorized reporters. Increases the agent's
     *      delinquency count and decreases their credit score.
     *
     *      Emits:
     *      - DelinquencyReported event
     *      - ScoreUpdated event (if score changed)
     *      - CreditScoreThreshold event (if threshold crossed)
     *
     * @param agent Address of the AI agent
     * @param amount Amount that was missed/delinquent
     * @param reason Hash identifying the reason for delinquency
     */
    function reportDelinquency(
        address agent,
        uint256 amount,
        bytes32 reason
    ) external override onlyAuthorized nonReentrant {
        require(agent != address(0), "AgentCreditScore: zero address");
        require(amount > 0, "AgentCreditScore: zero amount");

        CreditScore storage profile = _creditProfiles[agent];
        uint256 oldScore = profile.totalScore;

        // Update delinquency counters
        profile.delinquencies += 1;
        profile.missedPayments += 1;
        profile.totalPayments += 1;

        // Reduce credit available
        if (profile.creditAvailable >= amount) {
            profile.creditAvailable -= amount;
        } else {
            profile.creditAvailable = 0;
        }

        // Update last payment timestamp
        profile.lastPaymentTimestamp = block.timestamp;

        // Recalculate score
        _recalculateScore(agent);

        // Emit events
        emit DelinquencyReported(
            agent,
            msg.sender,
            amount,
            reason,
            block.timestamp
        );

        if (profile.totalScore != oldScore) {
            emit ScoreUpdated(
                agent,
                oldScore,
                profile.totalScore,
                profile.dimensions
            );

            _checkThreshold(agent, oldScore, profile.totalScore);
        }
    }

    /**
     * @notice Report recovery from a delinquency
     * @dev Only callable by authorized reporters. Increases the agent's
     *      recovery count and improves their credit score.
     *
     *      Emits:
     *      - RecoveryEvent
     *      - ScoreUpdated event (if score changed)
     *      - CreditScoreThreshold event (if threshold crossed)
     *
     * @param agent Address of the AI agent
     * @param recoveredAmount Amount that was recovered
     */
    function reportRecovery(
        address agent,
        uint256 recoveredAmount
    ) external override onlyAuthorized nonReentrant {
        require(agent != address(0), "AgentCreditScore: zero address");
        require(recoveredAmount > 0, "AgentCreditScore: zero amount");

        CreditScore storage profile = _creditProfiles[agent];
        uint256 oldScore = profile.totalScore;

        // Update recovery counters
        profile.recoveries += 1;
        profile.creditUsed += recoveredAmount;

        // Recalculate score
        _recalculateScore(agent);

        // Emit events
        emit RecoveryEvent(
            agent,
            recoveredAmount,
            profile.totalScore,
            block.timestamp
        );

        if (profile.totalScore != oldScore) {
            emit ScoreUpdated(
                agent,
                oldScore,
                profile.totalScore,
                profile.dimensions
            );

            _checkThreshold(agent, oldScore, profile.totalScore);
        }
    }

    // ============================================================
    //                  AUTHORIZATION FUNCTIONS
    // ============================================================

    /// @inheritdoc IAgentCreditScore
    function authorizeReporter(address reporter) external override onlyOwner {
        require(reporter != address(0), "AgentCreditScore: zero address");
        _authorizedReporters[reporter] = true;
    }

    /// @inheritdoc IAgentCreditScore
    function deauthorizeReporter(address reporter) external override onlyOwner {
        _authorizedReporters[reporter] = false;
    }

    /// @inheritdoc IAgentCreditScore
    function isAuthorizedReporter(address reporter) external view override returns (bool) {
        return _authorizedReporters[reporter];
    }

    // ============================================================
    //                    INTERNAL FUNCTIONS
    // ============================================================

    /**
     * @notice Recalculate the credit score for an agent
     * @dev Uses the ScoreCalculator library to compute each dimension
     *      and combine them into the final score.
     * @param agent Address of the AI agent
     */
    function _recalculateScore(address agent) internal {
        CreditScore storage profile = _creditProfiles[agent];

        // Calculate each dimension
        uint256 timeliness = ScoreCalculator.calculateTimelinessScore(
            profile.onTimePayments,
            profile.latePayments,
            profile.missedPayments
        );

        uint256 utilization = ScoreCalculator.calculateUtilizationScore(
            profile.creditUsed,
            profile.creditAvailable
        );

        uint256 consistency = ScoreCalculator.calculateConsistencyScore(
            profile.totalPayments > 5 ? profile.totalPayments - 2 : 0,
            profile.totalPayments
        );

        uint256 diversity = ScoreCalculator.calculateDiversityScore(
            profile.uniquePaymentTypes,
            profile.totalPayments
        );

        uint256 recovery = ScoreCalculator.calculateRecoveryScore(
            profile.recoveries,
            profile.delinquencies
        );

        // Update dimensions
        profile.dimensions = ScoreDimensions({
            timeliness: timeliness,
            utilization: utilization,
            consistency: consistency,
            diversity: diversity,
            recovery: recovery
        });

        // Calculate total score
        profile.totalScore = ScoreCalculator.calculateTotalScore(
            timeliness,
            utilization,
            consistency,
            diversity,
            recovery
        );
    }

    /**
     * @notice Check if a score threshold was crossed and emit event
     * @dev Compares old and new scores against all thresholds
     * @param agent Address of the AI agent
     * @param oldScore Previous score
     * @param newScore Updated score
     */
    function _checkThreshold(
        address agent,
        uint256 oldScore,
        uint256 newScore
    ) internal {
        uint256[] memory thresholds = new uint256[](5);
        thresholds[0] = THRESHOLD_EXCELLENT;
        thresholds[1] = THRESHOLD_VERY_GOOD;
        thresholds[2] = THRESHOLD_GOOD;
        thresholds[3] = THRESHOLD_FAIR;
        thresholds[4] = THRESHOLD_POOR;

        for (uint256 i = 0; i < thresholds.length; i++) {
            uint256 threshold = thresholds[i];
            // Check if we crossed this threshold (up or down)
            if (
                (oldScore < threshold && newScore >= threshold) ||
                (oldScore >= threshold && newScore < threshold)
            ) {
                emit CreditScoreThreshold(
                    agent,
                    oldScore,
                    newScore,
                    threshold
                );
            }
        }
    }
}
