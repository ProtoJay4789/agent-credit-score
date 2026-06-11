// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IAgentCreditScore
 * @notice Interface for the Agent Credit Score system
 * @dev Defines the credit scoring structure and function signatures for AI agent payment behavior
 */
interface IAgentCreditScore {

    /// @notice Credit score dimensions with their weights
    struct ScoreDimensions {
        uint256 timeliness;      // Weight: 30%
        uint256 utilization;     // Weight: 25%
        uint256 consistency;     // Weight: 20%
        uint256 diversity;       // Weight: 15%
        uint256 recovery;        // Weight: 10%
    }

    /// @notice Complete credit profile for an AI agent
    struct CreditScore {
        uint256 totalScore;             // 0-850
        ScoreDimensions dimensions;
        uint256 onTimePayments;
        uint256 latePayments;
        uint256 missedPayments;
        uint256 creditUsed;
        uint256 creditAvailable;
        uint256 totalPayments;
        uint256 uniquePaymentTypes;
        uint256 delinquencies;
        uint256 recoveries;
        uint256 lastPaymentTimestamp;
        uint256 createdAt;
    }

    /// @notice Emitted when an agent's credit score is updated
    event ScoreUpdated(
        address indexed agent,
        uint256 oldScore,
        uint256 newScore,
        ScoreDimensions dimensions
    );

    /// @notice Emitted when a payment is reported for an agent
    event PaymentReported(
        address indexed agent,
        address indexed reporter,
        uint256 amount,
        bytes32 paymentType,
        bool onTime,
        uint256 timestamp
    );

    /// @notice Emitted when a delinquency is reported
    event DelinquencyReported(
        address indexed agent,
        address indexed reporter,
        uint256 amount,
        bytes32 reason,
        uint256 timestamp
    );

    /// @notice Emitted when an agent recovers from delinquency
    event RecoveryEvent(
        address indexed agent,
        uint256 recoveredAmount,
        uint256 newScore,
        uint256 timestamp
    );

    /// @notice Emitted when an agent crosses a score threshold
    event CreditScoreThreshold(
        address indexed agent,
        uint256 oldScore,
        uint256 newScore,
        uint256 threshold
    );

    // ============================================================
    //                      CORE FUNCTIONS
    // ============================================================

    /**
     * @notice Get the total credit score for an agent
     * @param agent Address of the AI agent
     * @return score The credit score (0-850)
     */
    function getScore(address agent) external view returns (uint256 score);

    /**
     * @notice Get the full credit profile for an agent
     * @param agent Address of the AI agent
     * @return profile The complete CreditScore struct
     */
    function getCreditProfile(address agent) external view returns (CreditScore memory profile);

    /**
     * @notice Update the score for an agent based on current data
     * @param agent Address of the AI agent
     */
    function updateScore(address agent) external;

    /**
     * @notice Report a payment made by an agent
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
    ) external;

    /**
     * @notice Report a delinquent payment from an agent
     * @param agent Address of the AI agent
     * @param amount Amount that was missed/delinquent
     * @param reason Hash identifying the reason for delinquency
     */
    function reportDelinquency(
        address agent,
        uint256 amount,
        bytes32 reason
    ) external;

    /**
     * @notice Report recovery from a delinquency
     * @param agent Address of the AI agent
     * @param recoveredAmount Amount that was recovered
     */
    function reportRecovery(
        address agent,
        uint256 recoveredAmount
    ) external;

    // ============================================================
    //                    AUTHORIZATION
    // ============================================================

    /**
     * @notice Authorize a reporter to submit payment data
     * @param reporter Address to authorize
     */
    function authorizeReporter(address reporter) external;

    /**
     * @notice Remove authorization from a reporter
     * @param reporter Address to deauthorize
     */
    function deauthorizeReporter(address reporter) external;

    /**
     * @notice Check if an address is an authorized reporter
     * @param reporter Address to check
     * @return True if authorized
     */
    function isAuthorizedReporter(address reporter) external view returns (bool);
}
