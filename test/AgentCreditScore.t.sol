// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test, console2} from "forge-std/Test.sol";
import {AgentCreditScore} from "../src/AgentCreditScore.sol";
import {IAgentCreditScore} from "../src/interfaces/IAgentCreditScore.sol";
import {ScoreCalculator} from "../src/libraries/ScoreCalculator.sol";

/**
 * @title AgentCreditScoreTest
 * @notice Comprehensive test suite for the Agent Credit Score system
 */
contract AgentCreditScoreTest is Test {
    AgentCreditScore public scorer;
    address public owner;
    address public reporter;
    address public agent1;
    address public agent2;

    bytes32 constant PAYMENT_TYPE_CLOUD = keccak256("cloud_compute");
    bytes32 constant PAYMENT_TYPE_FLIGHT = keccak256("flight_booking");
    bytes32 constant PAYMENT_TYPE_API = keccak256("api_call");
    bytes32 constant REASON_INSUFFICIENT = keccak256("insufficient_funds");

    // Re-declare events from interface for testing
    event PaymentReported(
        address indexed agent,
        address indexed reporter,
        uint256 amount,
        bytes32 paymentType,
        bool onTime,
        uint256 timestamp
    );

    event DelinquencyReported(
        address indexed agent,
        address indexed reporter,
        uint256 amount,
        bytes32 reason,
        uint256 timestamp
    );

    event ScoreUpdated(
        address indexed agent,
        uint256 oldScore,
        uint256 newScore,
        IAgentCreditScore.ScoreDimensions dimensions
    );

    function setUp() public {
        owner = address(this);
        reporter = makeAddr("reporter");
        agent1 = makeAddr("agent1");
        agent2 = makeAddr("agent2");

        scorer = new AgentCreditScore();
        scorer.authorizeReporter(reporter);
    }

    // ============================================================
    //                    BASIC TESTS
    // ============================================================

    /**
     * @notice Test that new agent score starts at 0
     */
    function test_ScoreStartsAtZero() public view {
        uint256 score = scorer.getScore(agent1);
        assertEq(score, 0, "New agent should have score of 0");
    }

    /**
     * @notice Test that credit profile is initialized correctly
     */
    function test_CreditProfileStartsEmpty() public view {
        IAgentCreditScore.CreditScore memory profile = scorer.getCreditProfile(agent1);
        assertEq(profile.totalScore, 0);
        assertEq(profile.onTimePayments, 0);
        assertEq(profile.latePayments, 0);
        assertEq(profile.missedPayments, 0);
        assertEq(profile.totalPayments, 0);
        assertEq(profile.delinquencies, 0);
        assertEq(profile.recoveries, 0);
    }

    // ============================================================
    //                 PAYMENT REPORTING TESTS
    // ============================================================

    /**
     * @notice Test that reporting on-time payments increases score
     */
    function test_PaymentReportingIncreasesScore() public {
        // Report 10 on-time payments
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        uint256 score = scorer.getScore(agent1);
        assertGt(score, 0, "Score should increase after payments");
        assertGt(score, 100, "Score should be significantly above 0 after 10 on-time payments");
    }

    /**
     * @notice Test that late payments result in lower score than on-time
     */
    function test_LatePaymentsLowerScore() public {
        // Report 10 on-time payments for agent1
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        // Report 10 late payments for agent2
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent2, 100, PAYMENT_TYPE_CLOUD, false);
        }

        uint256 score1 = scorer.getScore(agent1);
        uint256 score2 = scorer.getScore(agent2);

        assertGt(score1, score2, "On-time payments should result in higher score");
    }

    // ============================================================
    //                 DELINQUENCY TESTS
    // ============================================================

    /**
     * @notice Test that delinquency decreases score
     */
    function test_DelinquencyDecreasesScore() public {
        // Build up a good score first
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        uint256 scoreBefore = scorer.getScore(agent1);
        assertGt(scoreBefore, 0, "Should have positive score");

        // Report delinquency
        vm.prank(reporter);
        scorer.reportDelinquency(agent1, 500, REASON_INSUFFICIENT);

        uint256 scoreAfter = scorer.getScore(agent1);
        assertLt(scoreAfter, scoreBefore, "Delinquency should decrease score");
    }

    /**
     * @notice Test that multiple delinquencies have cumulative effect
     */
    function test_MultipleDelinquencies() public {
        // Build up a score
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        uint256 scoreBefore = scorer.getScore(agent1);

        // First delinquency
        vm.prank(reporter);
        scorer.reportDelinquency(agent1, 500, REASON_INSUFFICIENT);
        uint256 scoreAfterFirst = scorer.getScore(agent1);

        // Second delinquency
        vm.prank(reporter);
        scorer.reportDelinquency(agent1, 300, REASON_INSUFFICIENT);
        uint256 scoreAfterSecond = scorer.getScore(agent1);

        assertLt(scoreAfterFirst, scoreBefore, "First delinquency should decrease score");
        assertLt(scoreAfterSecond, scoreAfterFirst, "Second delinquency should decrease score further");
    }

    // ============================================================
    //                  RECOVERY TESTS
    // ============================================================

    /**
     * @notice Test that recovery improves score after delinquency
     */
    function test_RecoveryImprovesScore() public {
        // Build score
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        // Delinquency
        vm.prank(reporter);
        scorer.reportDelinquency(agent1, 500, REASON_INSUFFICIENT);
        uint256 scoreAfterDelinquency = scorer.getScore(agent1);

        // Recovery
        vm.prank(reporter);
        scorer.reportRecovery(agent1, 500);
        uint256 scoreAfterRecovery = scorer.getScore(agent1);

        assertGt(scoreAfterRecovery, scoreAfterDelinquency, "Recovery should improve score");
    }

    // ============================================================
    //                 SCORING DIMENSION TESTS
    // ============================================================

    /**
     * @notice Test timeliness scoring calculation
     */
    function test_TimelinessScoring() public view {
        // All on-time = high score
        uint256 scoreAllOnTime = ScoreCalculator.calculateTimelinessScore(10, 0, 0);
        assertEq(scoreAllOnTime, 100, "All on-time should be 100");

        // All missed = 0
        uint256 scoreAllMissed = ScoreCalculator.calculateTimelinessScore(0, 0, 10);
        assertEq(scoreAllMissed, 0, "All missed should be 0");

        // Mixed: 8 on-time, 2 late
        uint256 scoreMixed = ScoreCalculator.calculateTimelinessScore(8, 2, 0);
        assertEq(scoreMixed, 90, "8 on-time + 2 late should be 90");
    }

    /**
     * @notice Test utilization scoring calculation
     */
    function test_UtilizationScoring() public view {
        // Zero utilization
        uint256 scoreZero = ScoreCalculator.calculateUtilizationScore(0, 1000);
        assertEq(scoreZero, 20, "Zero utilization should be 20");

        // 30% utilization (optimal)
        uint256 scoreOptimal = ScoreCalculator.calculateUtilizationScore(300, 1000);
        assertEq(scoreOptimal, 100, "30% utilization should be 100");

        // 100% utilization (overextended)
        uint256 scoreOverextended = ScoreCalculator.calculateUtilizationScore(1000, 1000);
        assertEq(scoreOverextended, 5, "100% utilization should be 5 (floor)");
    }

    /**
     * @notice Test consistency scoring calculation
     */
    function test_ConsistencyScoring() public view {
        // Perfect consistency
        uint256 scorePerfect = ScoreCalculator.calculateConsistencyScore(100, 100);
        assertEq(scorePerfect, 100, "Perfect consistency should be 100");

        // 50% consistency
        uint256 scoreHalf = ScoreCalculator.calculateConsistencyScore(50, 100);
        assertEq(scoreHalf, 50, "50% consistency should be 50");

        // No payments
        uint256 scoreNone = ScoreCalculator.calculateConsistencyScore(0, 0);
        assertEq(scoreNone, 0, "No payments should be 0");
    }

    /**
     * @notice Test diversity scoring calculation
     */
    function test_DiversityScoring() public view {
        // Single payment type
        uint256 scoreSingle = ScoreCalculator.calculateDiversityScore(1, 10);
        assertEq(scoreSingle, 10, "1 type should be 10");

        // Many payment types
        uint256 scoreMany = ScoreCalculator.calculateDiversityScore(10, 20);
        assertEq(scoreMany, 100, "10 types should be 100 (capped)");
    }

    /**
     * @notice Test recovery scoring calculation
     */
    function test_RecoveryScoring() public view {
        // No delinquencies = good default
        uint256 scoreNoDelinquency = ScoreCalculator.calculateRecoveryScore(0, 0);
        assertEq(scoreNoDelinquency, 80, "No delinquencies should be 80");

        // Full recovery
        uint256 scoreFullRecovery = ScoreCalculator.calculateRecoveryScore(5, 5);
        assertEq(scoreFullRecovery, 100, "Full recovery should be 100");

        // Partial recovery
        uint256 scorePartial = ScoreCalculator.calculateRecoveryScore(3, 5);
        assertEq(scorePartial, 60, "3/5 recovery should be 60");
    }

    /**
     * @notice Test total score calculation
     */
    function test_TotalScoreCalculation() public view {
        // All perfect scores
        uint256 scorePerfect = ScoreCalculator.calculateTotalScore(100, 100, 100, 100, 100);
        assertEq(scorePerfect, 850, "All 100s should produce 850");

        // All zeros
        uint256 scoreZero = ScoreCalculator.calculateTotalScore(0, 0, 0, 0, 0);
        assertEq(scoreZero, 0, "All 0s should produce 0");
    }

    // ============================================================
    //                    BOUNDARY TESTS
    // ============================================================

    /**
     * @notice Test that score cannot exceed 850
     */
    function test_ScoreCapAt850() public {
        // Report many on-time payments to maximize score
        for (uint256 i = 0; i < 50; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        uint256 score = scorer.getScore(agent1);
        assertLe(score, 850, "Score should never exceed 850");
    }

    /**
     * @notice Test that score cannot go below 0
     */
    function test_ScoreFloorAt0() public {
        // Report many delinquencies
        for (uint256 i = 0; i < 20; i++) {
            vm.prank(reporter);
            scorer.reportDelinquency(agent1, 1000, REASON_INSUFFICIENT);
        }

        uint256 score = scorer.getScore(agent1);
        assertGe(score, 0, "Score should never go below 0");
    }

    // ============================================================
    //                 AUTHORIZATION TESTS
    // ============================================================

    /**
     * @notice Test that only authorized reporters can report payments
     */
    function test_UnauthorizedReporterReverts() public {
        address unauthorized = makeAddr("unauthorized");

        vm.prank(unauthorized);
        vm.expectRevert("AgentCreditScore: caller not authorized");
        scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
    }

    /**
     * @notice Test that owner can authorize and deauthorize reporters
     */
    function test_AuthorizationManagement() public {
        address newReporter = makeAddr("newReporter");

        // Initially not authorized
        assertFalse(scorer.isAuthorizedReporter(newReporter));

        // Authorize
        scorer.authorizeReporter(newReporter);
        assertTrue(scorer.isAuthorizedReporter(newReporter));

        // Deauthorize
        scorer.deauthorizeReporter(newReporter);
        assertFalse(scorer.isAuthorizedReporter(newReporter));
    }

    // ============================================================
    //                    EVENT TESTS
    // ============================================================

    /**
     * @notice Test that PaymentReported event is emitted
     */
    function test_PaymentReportedEvent() public {
        vm.prank(reporter);
        vm.expectEmit(true, true, true, true);
        emit PaymentReported(
            agent1,
            reporter,
            100,
            PAYMENT_TYPE_CLOUD,
            true,
            block.timestamp
        );
        scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
    }

    /**
     * @notice Test that DelinquencyReported event is emitted
     */
    function test_DelinquencyReportedEvent() public {
        vm.prank(reporter);
        vm.expectEmit(true, true, true, true);
        emit DelinquencyReported(
            agent1,
            reporter,
            500,
            REASON_INSUFFICIENT,
            block.timestamp
        );
        scorer.reportDelinquency(agent1, 500, REASON_INSUFFICIENT);
    }

    // ============================================================
    //                 EDGE CASE TESTS
    // ============================================================

    /**
     * @notice Test that zero address is rejected
     */
    function test_ZeroAddressReverts() public {
        vm.prank(reporter);
        vm.expectRevert("AgentCreditScore: zero address");
        scorer.reportPayment(address(0), 100, PAYMENT_TYPE_CLOUD, true);
    }

    /**
     * @notice Test that zero amount is rejected
     */
    function test_ZeroAmountReverts() public {
        vm.prank(reporter);
        vm.expectRevert("AgentCreditScore: zero amount");
        scorer.reportPayment(agent1, 0, PAYMENT_TYPE_CLOUD, true);
    }

    /**
     * @notice Test multiple agents can have independent scores
     */
    function test_IndependentAgentScores() public {
        // Agent1 gets on-time payments
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(reporter);
            scorer.reportPayment(agent1, 100, PAYMENT_TYPE_CLOUD, true);
        }

        // Agent2 gets delinquencies
        for (uint256 i = 0; i < 5; i++) {
            vm.prank(reporter);
            scorer.reportDelinquency(agent2, 100, REASON_INSUFFICIENT);
        }

        uint256 score1 = scorer.getScore(agent1);
        uint256 score2 = scorer.getScore(agent2);

        assertGt(score1, 0, "Agent1 should have positive score");
        assertEq(score2, 0, "Agent2 should have 0 score");
        assertGt(score1, score2, "Agent1 should score higher than Agent2");
    }
}
