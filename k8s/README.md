# Deploy Hop Web on Onyxia

From a VS Code PySpark terminal with Kubernetes access, use the same namespace as the Spark service. The manifest defines Apache Hop 2.19.0, a 1 GiB persistent volume claim and a ClusterIP service on port 8080.

Create the `hop-s3` Secret in that namespace with your own temporary Onyxia credentials, using the course's **Create the secrets** step. [Course deployment lab](https://github.com/adaltas/ece-bigdata-2026-fall/blob/main/11.hop/lab-2-1-deployment.md)

From the repository root, create the Tomcat ConfigMap and apply the manifest:

```bash
namespace=$(cat /var/run/secrets/kubernetes.io/serviceaccount/namespace)
kubectl -n "$namespace" create configmap hop-web-server-xml \
  --from-file=server.xml=k8s/server.xml --dry-run=client -o yaml \
  | kubectl -n "$namespace" apply -f -
kubectl -n "$namespace" apply -f k8s/hop-web.yaml
kubectl -n "$namespace" rollout status deployment/hop-web
```

For a new installation, register the `hop-project` project with home `/home/hop/hop-project` and use the `local` run configuration. Then follow the pipeline instructions. [Course project registration](https://github.com/adaltas/ece-bigdata-2026-fall/blob/main/11.hop/lab-2-2.md#project-registration) · [Hop pipeline](../src/hop/README.md)
