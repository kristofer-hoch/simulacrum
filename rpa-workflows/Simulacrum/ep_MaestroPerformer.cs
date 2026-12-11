using System;
using System.Collections.Generic;
using Newtonsoft.Json;
using UiPath.CodedWorkflows;
using UiPath.Core;

using Simulacrum.Models;

namespace Simulacrum
{
    public class ep_MaestroPerformer : CodedWorkflow
    {        
        [Workflow]
        public (string out_OutputData, string out_Status) Execute(string in_InputData)
        {
            var out_OutputData = string.Empty;
            var out_Status = "Incomplete";
            services.OutputLoggerService.Log("Starting the process");
            
            
            try {
                
                var specificContent = JsonConvert.DeserializeObject<Dictionary<string, object>>(in_InputData)  ?? new Dictionary<string, object>();
                var transactionItem = new QueueItem
                {
                    SpecificContent = specificContent
                };
                transactionItem.Reference = Guid.NewGuid().ToString();
                
                try {
                    services.OutputLoggerService.Log("Getting the process configuration");
                    Config = workflows.GetConfiguration(false);
                }
                catch(Exception e) {
                    var message = string.Format("Could not get configuration at the start of the process: {0}", e.Message);
                    services.OutputLoggerService.Log(message, LogLevel.Fatal, null);
                    throw;
                }
                
                try {
                    var updatedTransactionItem = workflows.Process(Config, transactionItem);
                    out_OutputData = JsonConvert.SerializeObject(transactionItem.Output);
                    out_Status = "Successful";
                }
                catch(BusinessRuleException) {
                    throw;
                }
                catch(Exception){
                    throw;
                }
                
                services.OutputLoggerService.Log("Process completed");
            }
            catch (Exception e) {
                services.OutputLoggerService.Log(string.Format("Exception: {0}", e.Message));
                workflows.GlobalException(e);
                
                throw;
            }

            return (out_OutputData: out_OutputData, out_Status: out_Status);
        }
        
        private Configuration Config { get; set; }
        
        private Dictionary<string, object> StandardLogFields { get; set; }
    }
}