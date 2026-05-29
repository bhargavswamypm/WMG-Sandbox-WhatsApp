public class PipelineMetrics {
    @AuraEnabled public Integer count;
    @AuraEnabled public Decimal amount;

    public PipelineMetrics(Integer count, Decimal amount) {
        this.count = count;
        this.amount = amount;
    }
}