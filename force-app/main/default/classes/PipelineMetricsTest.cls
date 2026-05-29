@IsTest
public class PipelineMetricsTest {

    @IsTest
    static void testPipelineMetricsConstructor() {
        // Arrange
        Integer expectedCount = 5;
        Decimal expectedAmount = 150000.50;

        // Act
        PipelineMetrics metrics = new PipelineMetrics(expectedCount, expectedAmount);

        // Assert
        System.assertEquals(
            expectedCount,
            metrics.count,
            'Count value should be set correctly'
        );

        System.assertEquals(
            expectedAmount,
            metrics.amount,
            'Amount value should be set correctly'
        );
    }

    @IsTest
    static void testPipelineMetricsWithZeroValues() {
        // Arrange
        Integer expectedCount = 0;
        Decimal expectedAmount = 0;

        // Act
        PipelineMetrics metrics = new PipelineMetrics(expectedCount, expectedAmount);

        // Assert
        System.assertEquals(0, metrics.count, 'Count should be zero');
        System.assertEquals(0, metrics.amount, 'Amount should be zero');
    }
}